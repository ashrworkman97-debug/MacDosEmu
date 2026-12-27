//! Minimal X8A7-6432 interpreter with guest-addressable RAM.
//! The instruction set remains intentionally limited to console output and HALT.

use std::ffi::c_void;
use std::ptr;

const OP_WRITE_CHAR: u32 = 0x01;
const OP_HALT: u32 = 0x3f;
pub const DEFAULT_RAM_SIZE: usize = 512 * 1024 * 1024;
const MESSAGE: &[u8] = b"X8A7-6432 native core online.\nThe guest program ran on the Rust CPU interpreter.\nThis is a bring-up monitor, not an operating system.\n";

pub struct Machine {
    pc: usize,
    program: Vec<u32>,
    console: Vec<u8>,
    ram: Vec<u8>,
    halted: bool,
    steps: u64,
}

impl Machine {
    fn new() -> Option<Self> {
        Self::new_with_ram(DEFAULT_RAM_SIZE)
    }

    fn new_with_ram(ram_size: usize) -> Option<Self> {
        let mut ram = Vec::new();
        ram.try_reserve_exact(ram_size).ok()?;
        ram.resize(ram_size, 0);

        let mut program: Vec<u32> = MESSAGE
            .iter()
            .map(|byte| (OP_WRITE_CHAR << 24) | u32::from(*byte))
            .collect();
        program.push(OP_HALT << 24);

        Some(Self {
            pc: 0,
            program,
            console: Vec::new(),
            ram,
            halted: false,
            steps: 0,
        })
    }

    fn reset(&mut self) {
        self.pc = 0;
        self.console.clear();
        self.ram.fill(0);
        self.halted = false;
        self.steps = 0;
    }

    fn read_byte(&self, address: usize) -> Option<u8> {
        self.ram.get(address).copied()
    }

    fn write_byte(&mut self, address: usize, value: u8) -> bool {
        match self.ram.get_mut(address) {
            Some(slot) => {
                *slot = value;
                true
            }
            None => false,
        }
    }

    fn step(&mut self) -> bool {
        if self.halted {
            return false;
        }

        let instruction = match self.program.get(self.pc) {
            Some(value) => *value,
            None => {
                self.halted = true;
                return false;
            }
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
        while !self.halted {
            self.step();
        }
    }
}

#[no_mangle]
pub extern "C" fn x8a7_machine_new() -> *mut c_void {
    match Machine::new() {
        Some(machine) => Box::into_raw(Box::new(machine)) as *mut c_void,
        None => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_free(machine: *mut c_void) {
    if !machine.is_null() {
        drop(Box::from_raw(machine as *mut Machine));
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_reset(machine: *mut c_void) {
    if let Some(machine) = (machine as *mut Machine).as_mut() {
        machine.reset();
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_run(machine: *mut c_void) -> u64 {
    match (machine as *mut Machine).as_mut() {
        Some(machine) => {
            machine.run();
            machine.steps
        }
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_step(machine: *mut c_void) -> u64 {
    match (machine as *mut Machine).as_mut() {
        Some(machine) => {
            machine.step();
            machine.steps
        }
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
    let Some(machine) = (machine as *mut Machine).as_ref() else {
        return 0;
    };
    if output.is_null() || capacity == 0 {
        return 0;
    }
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

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_ram_size(machine: *mut c_void) -> usize {
    match (machine as *mut Machine).as_ref() {
        Some(machine) => machine.ram.len(),
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_read_byte(
    machine: *mut c_void,
    address: usize,
    output: *mut u8,
) -> bool {
    if output.is_null() {
        return false;
    }
    let Some(machine) = (machine as *mut Machine).as_ref() else {
        return false;
    };
    match machine.read_byte(address) {
        Some(value) => {
            *output = value;
            true
        }
        None => false,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_write_byte(
    machine: *mut c_void,
    address: usize,
    value: u8,
) -> bool {
    match (machine as *mut Machine).as_mut() {
        Some(machine) => machine.write_byte(address, value),
        None => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn small_machine() -> Machine {
        Machine::new_with_ram(64 * 1024).expect("small test RAM allocation should succeed")
    }

    #[test]
    fn guest_program_prints_message_and_halts() {
        let mut machine = small_machine();
        machine.run();
        assert!(machine.halted);
        assert_eq!(machine.console, MESSAGE);
        assert_eq!(machine.steps as usize, MESSAGE.len() + 1);
    }

    #[test]
    fn reset_restarts_guest_and_clears_ram() {
        let mut machine = small_machine();
        assert!(machine.write_byte(12, 0xa5));
        machine.run();
        machine.reset();
        assert_eq!(machine.pc, 0);
        assert!(machine.console.is_empty());
        assert_eq!(machine.read_byte(12), Some(0));
        assert!(!machine.halted);
        assert_eq!(machine.steps, 0);
    }

    #[test]
    fn single_step_executes_exactly_one_instruction() {
        let mut machine = small_machine();
        machine.step();
        assert_eq!(machine.steps, 1);
        assert_eq!(machine.console, vec![MESSAGE[0]]);
    }

    #[test]
    fn ram_reads_and_writes_valid_addresses() {
        let mut machine = small_machine();
        assert!(machine.write_byte(0, 0x5a));
        assert!(machine.write_byte(65_535, 0xc3));
        assert_eq!(machine.read_byte(0), Some(0x5a));
        assert_eq!(machine.read_byte(65_535), Some(0xc3));
    }

    #[test]
    fn ram_rejects_out_of_range_addresses() {
        let mut machine = small_machine();
        assert!(!machine.write_byte(65_536, 0xff));
        assert_eq!(machine.read_byte(65_536), None);
    }

    #[test]
    fn default_ram_configuration_is_512_mib() {
        assert_eq!(DEFAULT_RAM_SIZE, 512 * 1024 * 1024);
    }
}
