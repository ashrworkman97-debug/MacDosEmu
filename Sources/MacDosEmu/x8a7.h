#ifndef X8A7_CORE_H
#define X8A7_CORE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

void *x8a7_machine_new(void);
void x8a7_machine_free(void *machine);
void x8a7_machine_reset(void *machine);
uint64_t x8a7_machine_run(void *machine);
uint64_t x8a7_machine_step(void *machine);
size_t x8a7_machine_console_len(void *machine);
size_t x8a7_machine_console_copy(void *machine, uint8_t *output, size_t capacity);
bool x8a7_machine_is_halted(void *machine);
size_t x8a7_machine_ram_size(void *machine);
bool x8a7_machine_read_byte(void *machine, size_t address, uint8_t *output);
bool x8a7_machine_write_byte(void *machine, size_t address, uint8_t value);

// Device IDs: 0 = CPU, 1 = RAM, 2 = virtual disk.
bool x8a7_machine_device_ready(void *machine, uint32_t device_id);
bool x8a7_machine_disk_open(void *machine, const char *path, bool create, uint64_t size);
bool x8a7_machine_disk_read_sector(void *machine, uint8_t *output, size_t capacity);
bool x8a7_machine_disk_write_sector(void *machine, const uint8_t *input, size_t length);
size_t x8a7_machine_disk_name_len(void *machine);
size_t x8a7_machine_disk_name_copy(void *machine, uint8_t *output, size_t capacity);
uint64_t x8a7_machine_disk_read_bytes(void *machine);
uint64_t x8a7_machine_disk_written_bytes(void *machine);

#endif
