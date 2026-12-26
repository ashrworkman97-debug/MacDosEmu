# X8A7 bring-up ISA — draft 0.1

This is the intentionally small instruction subset used by the first native MacDosEmu milestone. It is not yet the complete X8A7-6432 architecture.

Every instruction is one 32-bit word. The high byte is the opcode.

| Opcode | Name | Behavior |
|---:|---|---|
| `0x01` | `WRITE_CHAR` | Append the low byte to the guest text console |
| `0x3F` | `HALT` | Stop guest execution |

The built-in guest program consists of a sequence of `WRITE_CHAR` instructions followed by one `HALT`. The Rust interpreter fetches and executes each word, advances the program counter, and counts executed instructions.

Future ISA work will define general registers, arithmetic, memory operations, branches, exceptions, and a stable memory map before those features are exposed in the UI.
