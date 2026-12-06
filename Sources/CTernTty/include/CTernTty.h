#ifndef C_TERN_TTY_H
#define C_TERN_TTY_H

// The system calls of the process's own terminal, for Swift callers that write no
// `unsafe`: every value is an integer or a struct returned by value, and every buffer a
// counted pointer that does not escape the call, which Swift imports as a `Span` or a
// `MutableSpan`. A descriptor is a C runtime file descriptor on every system; on Windows
// the calls reach its handle with `_get_osfhandle`.
//
// One terminal is open at a time in a process: its saved modes, the resets of the modes
// a session turned on, and the wake live here, so that a signal handler, a console
// control handler or the end of the program can restore the terminal without Swift.

#include <stddef.h>
#include <stdint.h>

// Swift reads the counts when it imports the header; a C compiler without bounds-safety
// attributes, this file's own build included, takes them as nothing.
#if defined(__has_feature) && __has_feature(bounds_safety_attributes)
#define TERN_TTY_COUNTED_BY(count) __attribute__((__counted_by__(count)))
#else
#define TERN_TTY_COUNTED_BY(count)
#endif
#define TERN_TTY_NOESCAPE __attribute__((noescape))
#define TERN_TTY_CLOSED_ENUM __attribute__((enum_extensibility(closed)))

#pragma clang assume_nonnull begin

/// What opening the terminal came to.
typedef enum TERN_TTY_CLOSED_ENUM {
  /// The terminal is open and raw.
  tern_tty_open_done,
  /// Another open terminal of this process holds it.
  tern_tty_open_in_use,
  /// The input or the output is not a terminal.
  tern_tty_open_not_a_terminal,
  /// The wake could not be made: `code` says why.
  tern_tty_open_wake_failed,
  /// The terminal refused raw mode, which is undone again: `code` says why.
  tern_tty_open_raw_mode_failed,
} tern_tty_open_outcome;

/// The outcome of `tern_tty_open` and the system's code of a failure.
typedef struct {
  tern_tty_open_outcome outcome;
  int32_t code;
} tern_tty_open_result;

/// What one read gave.
typedef enum TERN_TTY_CLOSED_ENUM {
  /// `count` bytes, at the buffer's start.
  tern_tty_read_bytes,
  /// The input ended.
  tern_tty_read_closed,
  /// Nothing came for the program before the time ran out, or the console's event was not
  /// text.
  tern_tty_read_timed_out,
  /// The wake ended the read.
  tern_tty_read_woken,
  /// The system refused the read: `code` says why.
  tern_tty_read_failed,
} tern_tty_read_outcome;

/// The outcome of `tern_tty_read`, the system's code of a failure and the bytes' count.
typedef struct {
  tern_tty_read_outcome outcome;
  int32_t code;
  size_t count;
} tern_tty_read_result;

/// What closing the terminal came to.
typedef enum TERN_TTY_CLOSED_ENUM {
  /// The resets were written and the modes put back, or no terminal was open.
  tern_tty_close_done,
  /// The resets could not be written; the modes were put back all the same.
  tern_tty_close_write_failed,
  /// The modes could not be put back.
  tern_tty_close_restore_failed,
} tern_tty_close_outcome;

/// The outcome of `tern_tty_close` and the system's code of a failure.
typedef struct {
  tern_tty_close_outcome outcome;
  int32_t code;
} tern_tty_close_result;

/// A terminal's size in cells, both 0 when the system cannot say.
typedef struct {
  int32_t columns;
  int32_t rows;
} tern_tty_window;

/// UTF-8 written by `tern_tty_utf16_to_utf8`: its count, and a high surrogate the units
/// ended on, held for the next call (0 when none is held).
typedef struct {
  size_t count;
  uint16_t held;
} tern_tty_utf8_result;

/// Takes the process's terminal: `input` and `output` must be terminals and no other
/// open terminal of this process may hold it. Saves the input's modes, then restores them
/// before SIGINT, SIGTERM, SIGHUP, SIGQUIT or a crash's signal ends the program (on
/// Windows, a console control event or an unhandled exception), and at its `exit`, and
/// only then puts the input in raw mode: no echo, no line editing, no signals from keys,
/// output processing kept. Such a signal then takes its default action, whatever handler
/// the program had set; one the program ignores stays ignored. On Windows it turns on the
/// console's virtual terminal input and output and makes its output code page UTF-8. A
/// failure gives back all it did.
tern_tty_open_result tern_tty_open(int32_t input, int32_t output);

/// Keeps `bytes` as what turns the session's input modes off, which a close, a signal or
/// the program's end writes before putting the modes back. Up to 64 bytes are kept. Only
/// the terminal's owner calls it, and it keeps nothing once a restore has begun.
void tern_tty_note_resets(size_t count,
                          const uint8_t *TERN_TTY_COUNTED_BY(count) TERN_TTY_NOESCAPE bytes);

/// Writes the resets last noted, then puts the input's modes back, gives back the signal
/// handlers' places to those before, and frees the terminal for another open. Does
/// nothing when no terminal is open.
tern_tty_close_result tern_tty_close(void);

/// Waits up to `milliseconds` (negative: no limit) for the terminal's input or the wake,
/// then reads what is there into `buffer`. On Windows the console's text arrives as
/// UTF-8, at most a third of `capacity` less one in UTF-16 units each read.
tern_tty_read_result tern_tty_read(int32_t input, size_t capacity,
                                   uint8_t *TERN_TTY_COUNTED_BY(capacity)
                                       TERN_TTY_NOESCAPE buffer,
                                   int32_t milliseconds);

/// Writes all of `bytes` to `descriptor`, any descriptor: 0, or the system's code.
int32_t tern_tty_write(int32_t descriptor, size_t count,
                       const uint8_t *TERN_TTY_COUNTED_BY(count) TERN_TTY_NOESCAPE bytes);

/// Ends the current read with `tern_tty_read_woken`, or the next one when none waits;
/// wakes before one read count once. Any thread may call it, before or after a close.
void tern_tty_wake(void);

/// The size of the terminal `output` writes to.
tern_tty_window tern_tty_size(int32_t output);

/// Opens the file at `path`, UTF-8 without a terminating NUL, for appending, creating it
/// with mode 0644 when it is missing: the descriptor, or the negative system code
/// (`EINVAL` for a NUL in the path, `ENAMETOOLONG` for a path longer than the system
/// takes). On Windows the descriptor is the C runtime's, opened in binary mode.
int32_t tern_tty_open_append(size_t count,
                             const uint8_t *TERN_TTY_COUNTED_BY(count) TERN_TTY_NOESCAPE path);

/// Closes `descriptor`, any descriptor: 0, or the system's code.
int32_t tern_tty_close_descriptor(int32_t descriptor);

/// Writes the console text `units`, UTF-16, to `bytes` as UTF-8, `held` first: a high
/// surrogate the units end on is held, not written, and an unpaired surrogate becomes
/// U+FFFD. Each unit takes at most 3 bytes; what does not fit in `capacity` is dropped.
tern_tty_utf8_result tern_tty_utf16_to_utf8(
    uint16_t held, size_t count,
    const uint16_t *TERN_TTY_COUNTED_BY(count) TERN_TTY_NOESCAPE units, size_t capacity,
    uint8_t *TERN_TTY_COUNTED_BY(capacity) TERN_TTY_NOESCAPE bytes);

#if !defined(_WIN32)

/// A pseudo-terminal for the tests: the controller's and the device's descriptors and the
/// device's number, or the system's code.
typedef struct {
  int32_t controller;
  int32_t device;
  int32_t number;
  int32_t code;
} tern_tty_pty;

/// A terminal's mode flags as numbers, or the system's code.
typedef struct {
  uint64_t input;
  uint64_t output;
  uint64_t control;
  uint64_t local;
  int32_t code;
} tern_tty_modes;

/// Opens a pseudo-terminal, for the tests.
tern_tty_pty tern_tty_pty_open(void);

/// Opens the device of the pseudo-terminal numbered `number` again, as another process
/// does: the descriptor, or the negative system code.
int32_t tern_tty_pty_reopen(int32_t number);

/// Sets the pseudo-terminal's size: 0, or the system's code.
int32_t tern_tty_pty_resize(int32_t controller, int32_t columns, int32_t rows);

/// Waits up to `milliseconds` for `descriptor` to have bytes, then reads them into
/// `buffer`: how many, 0 when none came, or the negative system code.
int32_t tern_tty_pty_read(int32_t descriptor, size_t capacity,
                          uint8_t *TERN_TTY_COUNTED_BY(capacity) TERN_TTY_NOESCAPE buffer,
                          int32_t milliseconds);

/// The modes of the terminal `descriptor`.
tern_tty_modes tern_tty_modes_of(int32_t descriptor);

/// Makes the next `tern_tty_open` fail to enter raw mode with `code`, for the tests.
void tern_tty_fail_raw_mode_for_testing(int32_t code);

/// Makes the next `tern_tty_close` send `number` to the process, unblocked on its thread,
/// after it writes the resets and before it puts the modes back, then wait there up to
/// five seconds for the signal to end the program, for the tests.
void tern_tty_raise_in_next_close_for_testing(int32_t number);

#endif

#pragma clang assume_nonnull end

#endif
