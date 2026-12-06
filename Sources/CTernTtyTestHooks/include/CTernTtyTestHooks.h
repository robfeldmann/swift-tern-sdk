#ifndef C_TERN_TTY_TEST_HOOKS_H
#define C_TERN_TTY_TEST_HOOKS_H

// The tests' hooks into `CTernTty`, which defines them only in a debug build. Only the
// tests depend on this target, so a client of the SDK sees none of them, and a release
// build holds none.

#include <stdint.h>

#if !defined(_WIN32)

/// Makes the next `tern_tty_open` fail to enter raw mode with `code`.
void tern_tty_fail_raw_mode_for_testing(int32_t code);

/// Makes the next `tern_tty_close` send `number` to the process, unblocked on its thread,
/// after it writes the resets and before it puts the modes back, then wait there up to
/// five seconds for the signal to end the program.
void tern_tty_raise_in_next_close_for_testing(int32_t number);

#endif

#endif
