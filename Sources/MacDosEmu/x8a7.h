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

#endif
