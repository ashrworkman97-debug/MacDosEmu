//! X8A7-6432 interpreter with guest RAM and a file-backed virtual disk.

use std::ffi::{c_void, CStr};
use std::fs::{File, OpenOptions};
use std::io::{Read, Seek, SeekFrom, Write};
use std::os::raw::c_char;
use std::path::Path;
use std::ptr;

const OP_WRITE_CHAR: u32 = 0x01;
const OP_HALT: u32 = 0x3f;
const DEVICE_CPU: u32 = 0;
const DEVICE_RAM: u32 = 1;
const DEVICE_DISK: u32 = 2;

#[derive(Clone, Copy)]
struct HardwareManager {
    cpu_ready: bool,
    ram_ready: bool,
    disk_ready: bool,
}

impl HardwareManager {
    fn device_ready(&self, id: u32) -> bool {
        match id {
            DEVICE_CPU => self.cpu_ready,
            DEVICE_RAM => self.ram_ready,
            DEVICE_DISK => self.disk_ready,
            _ => false,
        }
    }
}
pub const DEFAULT_RAM_SIZE: usize = 512 * 1024 * 1024;
pub const DEFAULT_DISK_SIZE: u64 = 16 * 1024 * 1024;
pub const DISK_SECTOR_SIZE: usize = 512;
const MESSAGE: &[u8] = b"X8A7-6432 native core online.\nThe guest program ran on the Rust CPU interpreter.\nThis is a bring-up monitor, not an operating system.\n";

pub struct Machine {
    pc: usize,
    program: Vec<u32>,
    console: Vec<u8>,
    ram: Vec<u8>,
    disk: Option<File>,
    disk_name: Vec<u8>,
    disk_read_bytes: u64,
    disk_written_bytes: u64,
    hardware: HardwareManager,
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
        let mut program: Vec<u32> = MESSAGE.iter()
            .map(|byte| (OP_WRITE_CHAR << 24) | u32::from(*byte))
            .collect();
        program.push(OP_HALT << 24);
        Some(Self {
            pc: 0, program, console: Vec::new(), ram,
            disk: None, disk_name: Vec::new(),
            disk_read_bytes: 0, disk_written_bytes: 0,
            hardware: HardwareManager { cpu_ready: true, ram_ready: true, disk_ready: false },
            halted: false, steps: 0,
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
            Some(slot) => { *slot = value; true }
            None => false,
        }
    }

    fn open_disk(&mut self, path: &Path, create: bool, size: u64) -> bool {
        let opened = OpenOptions::new().read(true).write(true).create(create).open(path);
        let mut file = match opened { Ok(file) => file, Err(_) => return false };
        if create {
            if file.metadata().map(|m| m.len()).unwrap_or(0) == 0 && file.set_len(size.max(512)).is_err() {
                return false;
            }
        }
        let name = path.file_name().unwrap_or(path.as_os_str()).to_string_lossy();
        self.disk_name = name.as_bytes().to_vec();
        self.disk = Some(file);
        self.hardware.disk_ready = true;
        self.disk_read_bytes = 0;
        self.disk_written_bytes = 0;
        true
    }

    fn read_sector(&mut self, output: &mut [u8]) -> bool {
        if output.len() != DISK_SECTOR_SIZE { return false; }
        let file = match self.disk.as_mut() { Some(file) => file, None => return false };
        if file.seek(SeekFrom::Start(0)).is_err() || file.read_exact(output).is_err() { return false; }
        self.disk_read_bytes += DISK_SECTOR_SIZE as u64;
        true
    }

    fn write_sector(&mut self, input: &[u8]) -> bool {
        if input.len() != DISK_SECTOR_SIZE { return false; }
        let file = match self.disk.as_mut() { Some(file) => file, None => return false };
        if file.seek(SeekFrom::Start(0)).is_err() || file.write_all(input).is_err() || file.flush().is_err() { return false; }
        self.disk_written_bytes += DISK_SECTOR_SIZE as u64;
        true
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
    match Machine::new() {
        Some(machine) => Box::into_raw(Box::new(machine)) as *mut c_void,
        None => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_free(machine: *mut c_void) {
    if !machine.is_null() { drop(Box::from_raw(machine as *mut Machine)); }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_reset(machine: *mut c_void) {
    if let Some(machine) = (machine as *mut Machine).as_mut() { machine.reset(); }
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
    match (machine as *mut Machine).as_ref() { Some(machine) => machine.console.len(), None => 0 }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_console_copy(machine: *mut c_void, output: *mut u8, capacity: usize) -> usize {
    let machine = match (machine as *mut Machine).as_ref() { Some(value) => value, None => return 0 };
    if output.is_null() || capacity == 0 { return 0; }
    let count = capacity.min(machine.console.len());
    ptr::copy_nonoverlapping(machine.console.as_ptr(), output, count);
    count
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_is_halted(machine: *mut c_void) -> bool {
    match (machine as *mut Machine).as_ref() { Some(machine) => machine.halted, None => true }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_ram_size(machine: *mut c_void) -> usize {
    match (machine as *mut Machine).as_ref() { Some(machine) => machine.ram.len(), None => 0 }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_read_byte(machine: *mut c_void, address: usize, output: *mut u8) -> bool {
    if output.is_null() { return false; }
    let machine = match (machine as *mut Machine).as_ref() { Some(value) => value, None => return false };
    match machine.read_byte(address) {
        Some(value) => { *output = value; true }
        None => false,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_write_byte(machine: *mut c_void, address: usize, value: u8) -> bool {
    match (machine as *mut Machine).as_mut() { Some(machine) => machine.write_byte(address, value), None => false }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_device_ready(machine: *mut c_void, device_id: u32) -> bool {
    match (machine as *mut Machine).as_ref() {
        Some(value) => value.hardware.device_ready(device_id),
        None => false,
    }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_open(machine: *mut c_void, path: *const c_char, create: bool, size: u64) -> bool {
    if path.is_null() { return false; }
    let machine = match (machine as *mut Machine).as_mut() { Some(value) => value, None => return false };
    let path = match CStr::from_ptr(path).to_str() { Ok(value) => value, Err(_) => return false };
    machine.open_disk(Path::new(path), create, size)
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_read_sector(machine: *mut c_void, output: *mut u8, capacity: usize) -> bool {
    if output.is_null() || capacity < DISK_SECTOR_SIZE { return false; }
    let machine = match (machine as *mut Machine).as_mut() { Some(value) => value, None => return false };
    let buffer = std::slice::from_raw_parts_mut(output, DISK_SECTOR_SIZE);
    machine.read_sector(buffer)
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_write_sector(machine: *mut c_void, input: *const u8, length: usize) -> bool {
    if input.is_null() || length != DISK_SECTOR_SIZE { return false; }
    let machine = match (machine as *mut Machine).as_mut() { Some(value) => value, None => return false };
    machine.write_sector(std::slice::from_raw_parts(input, DISK_SECTOR_SIZE))
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_name_len(machine: *mut c_void) -> usize {
    match (machine as *mut Machine).as_ref() { Some(value) => value.disk_name.len(), None => 0 }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_name_copy(machine: *mut c_void, output: *mut u8, capacity: usize) -> usize {
    let value = match (machine as *mut Machine).as_ref() { Some(value) => value, None => return 0 };
    if output.is_null() || capacity == 0 { return 0; }
    let count = capacity.min(value.disk_name.len());
    ptr::copy_nonoverlapping(value.disk_name.as_ptr(), output, count);
    count
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_read_bytes(machine: *mut c_void) -> u64 {
    match (machine as *mut Machine).as_ref() { Some(value) => value.disk_read_bytes, None => 0 }
}

#[no_mangle]
pub unsafe extern "C" fn x8a7_machine_disk_written_bytes(machine: *mut c_void) -> u64 {
    match (machine as *mut Machine).as_ref() { Some(value) => value.disk_written_bytes, None => 0 }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn small_machine() -> Machine {
        Machine::new_with_ram(64 * 1024).expect("small test RAM allocation should succeed")
    }

    fn temporary_disk() -> std::path::PathBuf {
        let nonce = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos();
        std::env::temp_dir().join(format!("x8a7-test-{}-{}.img", std::process::id(), nonce))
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

    #[test]
    fn hardware_manager_reports_cpu_ram_and_disk_state() {
        let path = temporary_disk();
        let mut machine = small_machine();
        assert!(machine.hardware.device_ready(DEVICE_CPU));
        assert!(machine.hardware.device_ready(DEVICE_RAM));
        assert!(!machine.hardware.device_ready(DEVICE_DISK));
        assert!(!machine.hardware.device_ready(99));
        assert!(machine.open_disk(&path, true, 4096));
        assert!(machine.hardware.device_ready(DEVICE_DISK));
        drop(machine);
        fs::remove_file(path).unwrap();
    }

    #[test]
    fn virtual_disk_creates_and_performs_real_sector_io() {
        let path = temporary_disk();
        let mut machine = small_machine();
        assert!(machine.open_disk(&path, true, 4096));
        let mut sector = [0u8; DISK_SECTOR_SIZE];
        sector[0] = 0x58;
        sector[1] = 0x38;
        assert!(machine.write_sector(&sector));
        let mut readback = [0u8; DISK_SECTOR_SIZE];
        assert!(machine.read_sector(&mut readback));
        assert_eq!(readback, sector);
        assert_eq!(machine.disk_written_bytes, 512);
        assert_eq!(machine.disk_read_bytes, 512);
        assert_eq!(fs::metadata(&path).unwrap().len(), 4096);
        drop(machine);
        fs::remove_file(path).unwrap();
    }
}
