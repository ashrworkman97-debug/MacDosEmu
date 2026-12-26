//! Minimal X8A7-6432 interpreter used by the native MacDosEmu application.
//! This first milestone intentionally implements only guest console output and HALT.

use std::ffi::c_void;
use std::ptr;

const OP_WRITE_CHAR: u32 = 0x01;
const OP_HALT: u32 = 0x3f;

const MESSAGE: &[u8] = b"X8A7-6432 native core online.\nThe guest program ran on the Rust CPU interpreter.\nThis is a bring-up monitor, not an operating system.\n";

pub struct Machine {
    pc: usize,
    program: Vec<u32>,
    console: Vec<u8>,
    halted: bool,
    steps: u64,
}

impl Machine {
    fn new() -> Self {
        let mut program: Vec<u32> = MESSAGE
            .iter()
            .map(|byte| (OP_WRITE_CHAR << 24) | u32::from(*byte))
            .collect();
        program.push(OP_HALT << 24);
        Self { pc: 0, program, console: Vec::new(), halted: false, steps: 0 }
    }

    fn step(&mut self) -> bool {
        if self.halted { return false; }
        let instruction = match self.program.get(self.pc) {
            Some(value) => *value,
            None => { self.halted = true; return false; }
        };
        self.pc += 1;
        self.steps += 1;

        match instruction >> 24 {
            OP_WRITE_CHAR => self.console.push((instruction & 0xff) as u8),
            OP_HALT => self.halted = true,
            _ => self.halted = true,
        }
        !self.halted
    }

    fn run(&mut self) {
        while !self.halted { self.step(); }
    }
}

#[no_mangle]
pub extern "C" fn x8a7_machine_new() -> *mut c_void {
    Box::into_raw(Box::new(Machine::new())) as *mut c_void
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_free(machine: *mut c_void) {
    if !machine.is_null() { drop(Box::from_raw(machine as *mut Machine)); }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_reset(machine: *mut c_void) {
    if let Some(machine) = (machine as *mut Machine).as_mut() {
        *machine = Machine::new();
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_run(machine: *mut c_void) -> u64 {
    match (machine as *mut Machine).as_mut() {
        Some(machine) => { machine.run(); machine.steps }
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_step(machine: *mut c_void) -> u64 {
    match (machine as *mut Machine).as_mut() {
        Some(machine) => { machine.step(); machine.steps }
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_console_len(machine: *mut c_void) -> usize {
    match (machine as *mut Machine).as_ref() {
        Some(machine) => machine.console.len(),
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_console_copy(
    machine: *mut c_void,
    output: *mut u8,
    capacity: usize,
) -> usize {
    let Some(machine) = (machine as *mut Machine).as_ref() else { return 0; };
    if output.is_null() || capacity == 0 { return 0; }
    let count = capacity.min(machine.console.len());
    ptr::copy_nonoverlapping(machine.console.as_ptr(), output, count);
    count
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_is_halted(machine: *mut c_void) -> bool {
    match (machine as *mut Machine).as_ref() {
        Some(machine) => machine.halted,
        None => true,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn guest_program_prints_message_and_halts() {
        let mut machine = Machine::new();
        machine.run();
        assert!(machine.halted);
        assert_eq!(machine.console, MESSAGE);
        assert_eq!(machine.steps as usize, MESSAGE.len() + 1);
    }

    #[test]
    fn reset_restarts_guest_program() {
        let mut machine = Machine::new();
        machine.run();
        machine = Machine::new();
        assert_eq!(machine.pc, 0);
        assert!(machine.console.is_empty());
        assert!(!machine.halted);
    }

    #[test]
    fn single_step_executes_exactly_one_instruction() {
        let mut machine = Machine::new();
        machine.step();
        assert_eq!(machine.steps, 1);
        assert_eq!(machine.console, vec![MESSAGE[0]]);
    }
}
