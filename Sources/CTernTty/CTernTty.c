// The terminal's system calls, behind `CTernTty.h`. Every warning is an error here, as in
// the Swift targets: this file is the one place the SDK's tty touches memory by hand.

#pragma clang diagnostic error "-Weverything"
#pragma clang diagnostic ignored "-Wc++-compat"
#pragma clang diagnostic ignored "-Wdeclaration-after-statement"
#pragma clang diagnostic ignored "-Wnullability-extension"
#pragma clang diagnostic ignored "-Wpadded"
#pragma clang diagnostic ignored "-Wunsafe-buffer-usage"
#pragma clang diagnostic ignored "-Wreserved-identifier"
#pragma clang diagnostic ignored "-Wreserved-macro-identifier"
#pragma clang diagnostic ignored "-Wunknown-warning-option"
#pragma clang diagnostic ignored "-Wpre-c11-compat"
// glibc's `sa_handler` is a macro that names a union member.
#pragma clang diagnostic ignored "-Wdisabled-macro-expansion"

#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "CTernTty.h"

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

// The console text's conversion is plain arithmetic, so every system has it and the
// tests check it on any of them.
static size_t tern_tty_put(uint32_t scalar, uint8_t *bytes, size_t capacity, size_t count) {
  uint8_t encoded[4];
  size_t length;
  if (scalar < 0x80) {
    encoded[0] = (uint8_t)scalar;
    length = 1;
  } else if (scalar < 0x800) {
    encoded[0] = (uint8_t)(0xC0 | (scalar >> 6));
    encoded[1] = (uint8_t)(0x80 | (scalar & 0x3F));
    length = 2;
  } else if (scalar < 0x10000) {
    encoded[0] = (uint8_t)(0xE0 | (scalar >> 12));
    encoded[1] = (uint8_t)(0x80 | ((scalar >> 6) & 0x3F));
    encoded[2] = (uint8_t)(0x80 | (scalar & 0x3F));
    length = 3;
  } else {
    encoded[0] = (uint8_t)(0xF0 | (scalar >> 18));
    encoded[1] = (uint8_t)(0x80 | ((scalar >> 12) & 0x3F));
    encoded[2] = (uint8_t)(0x80 | ((scalar >> 6) & 0x3F));
    encoded[3] = (uint8_t)(0x80 | (scalar & 0x3F));
    length = 4;
  }
  if (capacity - count < length) {
    return count;
  }
  for (size_t index = 0; index < length; index += 1) {
    bytes[count + index] = encoded[index];
  }
  return count + length;
}

tern_tty_utf8_result tern_tty_utf16_to_utf8(uint16_t held, size_t count, const uint16_t *units,
                                            size_t capacity, uint8_t *bytes) {
  size_t written = 0;
  for (size_t index = 0; index < count; index += 1) {
    uint16_t unit = units[index];
    if (held != 0) {
      if (unit >= 0xDC00 && unit <= 0xDFFF) {
        uint32_t scalar = 0x10000 + (((uint32_t)held - 0xD800) << 10) + ((uint32_t)unit - 0xDC00);
        written = tern_tty_put(scalar, bytes, capacity, written);
        held = 0;
        continue;
      }
      written = tern_tty_put(0xFFFD, bytes, capacity, written);
      held = 0;
    }
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      held = unit;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      written = tern_tty_put(0xFFFD, bytes, capacity, written);
    } else {
      written = tern_tty_put(unit, bytes, capacity, written);
    }
  }
  tern_tty_utf8_result result = {written, held};
  return result;
}

#if defined(_WIN32)
#define TERN_TTY_WINDOWS 1
#elif defined(__linux__) || (defined(__APPLE__) && TARGET_OS_OSX)
#define TERN_TTY_POSIX 1
#elif defined(__APPLE__)
// iOS and Apple's other systems have no terminal of their own: this file is empty there.
#else
#error "CTernTty has no terminal for this system."
#endif

#if defined(TERN_TTY_POSIX) || defined(TERN_TTY_WINDOWS)

#include <errno.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

// What a close, a signal or the program's end writes before putting the modes back: two
// buffers, and the index of the one published.
typedef struct {
  size_t count;
  uint8_t bytes[64];
} tern_tty_resets_buffer;
static tern_tty_resets_buffer tern_tty_resets[2];
static atomic_uint tern_tty_resets_published;
// One terminal at a time: 1 from an open until its close.
static atomic_int tern_tty_owned;
// 1 while the saved modes still need putting back; whoever swaps it to 0 restores.
static atomic_int tern_tty_armed;

// Called by an open, before it arms anything, so no restore reads the buffers meanwhile.
static void tern_tty_clear_resets(void) {
  tern_tty_resets[0].count = 0;
  atomic_store(&tern_tty_resets_published, 0);
}

static const tern_tty_resets_buffer *tern_tty_published_resets(void) {
  return &tern_tty_resets[atomic_load(&tern_tty_resets_published)];
}

// Only the tty's owner calls this, one call at a time, and never during its own close. It
// fills the buffer that is not published, then publishes it, so a restore in a signal
// handler or on another thread writes the old resets or the new ones, never a mix. A
// restore disarms before it reads which buffer is published, and a note after that writes
// nothing: otherwise a second note could refill the buffer that restore is writing out.
void tern_tty_note_resets(size_t count, const uint8_t *bytes) {
  if (atomic_load(&tern_tty_armed) == 0) {
    return;
  }
  if (count > sizeof tern_tty_resets[0].bytes) {
    count = sizeof tern_tty_resets[0].bytes;
  }
  unsigned next = 1 - atomic_load(&tern_tty_resets_published);
  memcpy(tern_tty_resets[next].bytes, bytes, count);
  tern_tty_resets[next].count = count;
  atomic_store(&tern_tty_resets_published, next);
}

#endif

#if defined(TERN_TTY_POSIX)

#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

static int tern_tty_input = -1;
static int tern_tty_output = -1;
static struct termios tern_tty_saved;
static atomic_int tern_tty_wake_read = -1;
static atomic_int tern_tty_wake_write = -1;
static bool tern_tty_exit_handler_added = false;

#if defined(TERN_TTY_TEST_HOOKS)
// The tests' hooks, which `Package.swift` builds only in a debug build; the hooks' header
// is in a target only the tests depend on, so a client sees no declaration of them.
#include "../CTernTtyTestHooks/include/CTernTtyTestHooks.h"

static atomic_int tern_tty_failure_for_testing;
static atomic_int tern_tty_signal_in_close_for_testing;

void tern_tty_fail_raw_mode_for_testing(int32_t code) {
  atomic_store(&tern_tty_failure_for_testing, code);
}

void tern_tty_raise_in_next_close_for_testing(int32_t number) {
  atomic_store(&tern_tty_signal_in_close_for_testing, number);
}

static void tern_tty_raise_in_close_for_testing(void) {
  int number = atomic_exchange(&tern_tty_signal_in_close_for_testing, 0);
  if (number == 0) {
    return;
  }
  // Sent to the process, as Darwin's `raise` falls back to on a dispatch worker thread, so
  // any thread may take it; this one waits inside the window, up to five seconds, for it
  // to end the program.
  sigset_t set;
  (void)sigemptyset(&set);
  (void)sigaddset(&set, number);
  (void)pthread_sigmask(SIG_UNBLOCK, &set, NULL);
  (void)kill(getpid(), number);
  struct timespec tick = {0, 100000000};
  for (int ticks = 0; ticks < 50; ticks += 1) {
    (void)nanosleep(&tick, NULL);
  }
}
#endif

static const int tern_tty_signals[] = {SIGINT, SIGTERM, SIGHUP, SIGQUIT, SIGSEGV,
                                       SIGBUS, SIGILL,  SIGTRAP, SIGABRT, SIGFPE};
#define TERN_TTY_SIGNAL_COUNT (sizeof tern_tty_signals / sizeof tern_tty_signals[0])
static struct sigaction tern_tty_previous[TERN_TTY_SIGNAL_COUNT];
static bool tern_tty_installed[TERN_TTY_SIGNAL_COUNT];

static int tern_tty_write_all(int descriptor, const uint8_t *bytes, size_t count) {
  size_t offset = 0;
  while (offset < count) {
    ssize_t written = write(descriptor, bytes + offset, count - offset);
    if (written >= 0) {
      offset += (size_t)written;
    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
      struct pollfd ready = {descriptor, POLLOUT, 0};
      (void)poll(&ready, 1, -1);
    } else if (errno != EINTR) {
      return errno;
    }
  }
  return 0;
}

// Async-signal-safe: a signal handler and the program's end call it.
static void tern_tty_restore_now(void) {
  if (atomic_exchange(&tern_tty_armed, 0) == 0) {
    return;
  }
  int saved_errno = errno;
  const tern_tty_resets_buffer *resets = tern_tty_published_resets();
  (void)tern_tty_write_all(tern_tty_output, resets->bytes, resets->count);
  (void)tcsetattr(tern_tty_input, TCSANOW, &tern_tty_saved);
  errno = saved_errno;
}

static void tern_tty_put_back_handlers(void) {
  for (size_t index = 0; index < TERN_TTY_SIGNAL_COUNT; index += 1) {
    if (tern_tty_installed[index]) {
      (void)sigaction(tern_tty_signals[index], &tern_tty_previous[index], NULL);
      tern_tty_installed[index] = false;
    }
  }
}

// Restores the terminal, sets the signal's default action, and raises it again: on
// return the signal, blocked while this runs, takes its default course and ends the
// program. Not the program's previous handler: one that returned would leave the program
// running with the terminal back in line mode while its `Tty` still holds it, and nothing
// armed to restore it again. Signals the program ignored have no handler of ours.
static void tern_tty_on_signal(int number) {
  tern_tty_restore_now();
  int saved_errno = errno;
  struct sigaction fallback;
  memset(&fallback, 0, sizeof fallback);
  fallback.sa_handler = SIG_DFL;
  (void)sigemptyset(&fallback.sa_mask);
  (void)sigaction(number, &fallback, NULL);
  (void)raise(number);
  errno = saved_errno;
}

static void tern_tty_on_exit(void) { tern_tty_restore_now(); }

static void tern_tty_install_handlers(void) {
  struct sigaction ours;
  memset(&ours, 0, sizeof ours);
  ours.sa_handler = tern_tty_on_signal;
  (void)sigemptyset(&ours.sa_mask);
  for (size_t index = 0; index < TERN_TTY_SIGNAL_COUNT; index += 1) {
    struct sigaction previous;
    if (sigaction(tern_tty_signals[index], NULL, &previous) != 0 ||
        previous.sa_handler == SIG_IGN) {
      // A signal the program ignores, as one started with `nohup`, stays ignored.
      continue;
    }
    tern_tty_previous[index] = previous;
    if (sigaction(tern_tty_signals[index], &ours, NULL) == 0) {
      tern_tty_installed[index] = true;
    }
  }
}

static int tern_tty_make_wake(void) {
  if (atomic_load(&tern_tty_wake_read) >= 0) {
    char drained[64];
    while (read(atomic_load(&tern_tty_wake_read), drained, sizeof drained) > 0) {
    }
    return 0;
  }
  int ends[2];
  if (pipe(ends) != 0) {
    return errno;
  }
  for (size_t index = 0; index < 2; index += 1) {
    if (fcntl(ends[index], F_SETFD, FD_CLOEXEC) != 0 ||
        fcntl(ends[index], F_SETFL, fcntl(ends[index], F_GETFL) | O_NONBLOCK) != 0) {
      int code = errno;
      (void)close(ends[0]);
      (void)close(ends[1]);
      return code;
    }
  }
  // Made once and never closed, so a wake from another thread never meets a closed or
  // reused descriptor.
  atomic_store(&tern_tty_wake_read, ends[0]);
  atomic_store(&tern_tty_wake_write, ends[1]);
  return 0;
}

static tern_tty_open_result tern_tty_open_failed(tern_tty_open_outcome outcome, int code) {
  atomic_store(&tern_tty_owned, 0);
  tern_tty_open_result result = {outcome, code};
  return result;
}

tern_tty_open_result tern_tty_open(int32_t input, int32_t output) {
  int unowned = 0;
  if (!atomic_compare_exchange_strong(&tern_tty_owned, &unowned, 1)) {
    tern_tty_open_result result = {tern_tty_open_in_use, 0};
    return result;
  }
  if (!isatty(input) || !isatty(output)) {
    return tern_tty_open_failed(tern_tty_open_not_a_terminal, 0);
  }
  int code = tern_tty_make_wake();
  if (code != 0) {
    return tern_tty_open_failed(tern_tty_open_wake_failed, code);
  }
  struct termios raw;
  if (tcgetattr(input, &raw) != 0) {
    return tern_tty_open_failed(tern_tty_open_raw_mode_failed, errno);
  }
  tern_tty_saved = raw;
  tern_tty_input = input;
  tern_tty_output = output;
  tern_tty_clear_resets();
  if (!tern_tty_exit_handler_added) {
    tern_tty_exit_handler_added = atexit(tern_tty_on_exit) == 0;
  }
  // Armed before raw mode, so no moment has raw mode with nothing to undo it.
  tern_tty_install_handlers();
  atomic_store(&tern_tty_armed, 1);
  raw.c_iflag &= ~(tcflag_t)(IGNBRK | BRKINT | PARMRK | ISTRIP | INLCR | IGNCR | ICRNL | IXON);
  raw.c_lflag &= ~(tcflag_t)(ECHO | ECHONL | ICANON | ISIG | IEXTEN);
  raw.c_cflag &= ~(tcflag_t)(CSIZE | PARENB);
  raw.c_cflag |= CS8;
  raw.c_cc[VMIN] = 1;
  raw.c_cc[VTIME] = 0;
#if defined(TERN_TTY_TEST_HOOKS)
  code = atomic_exchange(&tern_tty_failure_for_testing, 0);
#endif
  if (code == 0 && tcsetattr(input, TCSANOW, &raw) != 0) {
    code = errno;
  }
  if (code != 0) {
    atomic_store(&tern_tty_armed, 0);
    (void)tcsetattr(input, TCSANOW, &tern_tty_saved);
    tern_tty_put_back_handlers();
    return tern_tty_open_failed(tern_tty_open_raw_mode_failed, code);
  }
  tern_tty_open_result result = {tern_tty_open_done, 0};
  return result;
}

tern_tty_close_result tern_tty_close(void) {
  tern_tty_close_result result = {tern_tty_close_done, 0};
  if (atomic_load(&tern_tty_owned) == 0) {
    return result;
  }
  // Disarmed only once the terminal is back, so a signal in between still restores it.
  // That restore writes the resets a second time, and they begin with the kitty keyboard
  // pop (`CSI < u`): the second pop can take off an entry the program outside this one
  // pushed, which then finds its own keyboard mode gone. It is kept, because one writer
  // chosen by an atomic claim would leave the modes on when the signal lands while this
  // close writes, which is worse.
  if (atomic_load(&tern_tty_armed) != 0) {
    const tern_tty_resets_buffer *resets = tern_tty_published_resets();
    int code = tern_tty_write_all(tern_tty_output, resets->bytes, resets->count);
    if (code != 0) {
      result.outcome = tern_tty_close_write_failed;
      result.code = code;
    }
#if defined(TERN_TTY_TEST_HOOKS)
    tern_tty_raise_in_close_for_testing();
#endif
    while (tcsetattr(tern_tty_input, TCSANOW, &tern_tty_saved) != 0) {
      if (errno != EINTR) {
        result.outcome = tern_tty_close_restore_failed;
        result.code = errno;
        break;
      }
    }
    atomic_store(&tern_tty_armed, 0);
  }
  tern_tty_put_back_handlers();
  atomic_store(&tern_tty_owned, 0);
  return result;
}

tern_tty_read_result tern_tty_read(int32_t input, size_t capacity, uint8_t *buffer,
                                   int32_t milliseconds) {
  tern_tty_read_result result = {tern_tty_read_timed_out, 0, 0};
  int wake = atomic_load(&tern_tty_wake_read);
  struct pollfd ready[2] = {{input, POLLIN, 0}, {wake, POLLIN, 0}};
  int count = poll(ready, wake >= 0 ? 2 : 1, milliseconds < 0 ? -1 : milliseconds);
  if (count < 0) {
    if (errno != EINTR) {
      result.outcome = tern_tty_read_failed;
      result.code = errno;
    }
    return result;
  }
  // The input's bytes come first; a wake that came with them waits for the next read.
  if ((ready[0].revents & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) != 0) {
    ssize_t got = read(input, buffer, capacity);
    if (got > 0) {
      result.outcome = tern_tty_read_bytes;
      result.count = (size_t)got;
    } else if (got == 0 || errno == EIO) {
      // A terminal whose other end has gone reads as ended: 0 on macOS, EIO on Linux.
      result.outcome = tern_tty_read_closed;
    } else if (errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK) {
      result.outcome = tern_tty_read_failed;
      result.code = errno;
    }
    return result;
  }
  if (wake >= 0 && (ready[1].revents & POLLIN) != 0) {
    char drained[64];
    while (read(wake, drained, sizeof drained) > 0) {
    }
    result.outcome = tern_tty_read_woken;
  }
  return result;
}

int32_t tern_tty_write(int32_t descriptor, size_t count, const uint8_t *bytes) {
  return tern_tty_write_all(descriptor, bytes, count);
}

void tern_tty_wake(void) {
  int wake = atomic_load(&tern_tty_wake_write);
  if (wake >= 0) {
    // A full pipe already holds a wake: wakes before one read count once.
    uint8_t one = 1;
    (void)write(wake, &one, 1);
  }
}

tern_tty_window tern_tty_size(int32_t output) {
  tern_tty_window window = {0, 0};
  struct winsize size;
  if (ioctl(output, TIOCGWINSZ, &size) == 0) {
    window.columns = size.ws_col;
    window.rows = size.ws_row;
  }
  return window;
}

int32_t tern_tty_is_terminal(int32_t descriptor) { return isatty(descriptor) ? 1 : 0; }

int32_t tern_tty_open_append(size_t count, const uint8_t *path) {
  char terminated[PATH_MAX];
  if (memchr(path, 0, count) != NULL) {
    return -EINVAL;
  }
  if (count >= sizeof terminated) {
    return -ENAMETOOLONG;
  }
  memcpy(terminated, path, count);
  terminated[count] = 0;
  for (;;) {
    int descriptor = open(terminated, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
    if (descriptor >= 0) {
      return descriptor;
    }
    if (errno != EINTR) {
      return -errno;
    }
  }
}

int32_t tern_tty_close_descriptor(int32_t descriptor) {
  // A close that EINTR interrupts has still closed the descriptor on both systems.
  if (close(descriptor) != 0 && errno != EINTR) {
    return errno;
  }
  return 0;
}

tern_tty_pty tern_tty_pty_open(void) {
  tern_tty_pty pty = {-1, -1, -1, 0};
  int controller = posix_openpt(O_RDWR | O_NOCTTY);
  if (controller < 0) {
    pty.code = errno;
    return pty;
  }
  const char *name = NULL;
  if (fcntl(controller, F_SETFD, FD_CLOEXEC) != 0 || grantpt(controller) != 0 ||
      unlockpt(controller) != 0 || (name = ptsname(controller)) == NULL) {
    pty.code = errno;
    (void)close(controller);
    return pty;
  }
  int number = 0;
  for (const char *digit = name; *digit != 0; digit += 1) {
    if (*digit >= '0' && *digit <= '9') {
      number = number * 10 + (*digit - '0');
    } else {
      number = 0;
    }
  }
  int device = open(name, O_RDWR | O_NOCTTY | O_CLOEXEC);
  if (device < 0) {
    pty.code = errno;
    (void)close(controller);
    return pty;
  }
  pty.controller = controller;
  pty.device = device;
  pty.number = number;
  return pty;
}

int32_t tern_tty_pty_reopen(int32_t number) {
  char name[32];
#if defined(__APPLE__)
  (void)snprintf(name, sizeof name, "/dev/ttys%03d", number);
#else
  (void)snprintf(name, sizeof name, "/dev/pts/%d", number);
#endif
  int device = open(name, O_RDWR | O_NOCTTY | O_CLOEXEC);
  return device >= 0 ? device : -errno;
}

int32_t tern_tty_pty_resize(int32_t controller, int32_t columns, int32_t rows) {
  struct winsize size;
  memset(&size, 0, sizeof size);
  size.ws_col = (unsigned short)columns;
  size.ws_row = (unsigned short)rows;
  return ioctl(controller, TIOCSWINSZ, &size) == 0 ? 0 : errno;
}

int32_t tern_tty_pty_read(int32_t descriptor, size_t capacity, uint8_t *buffer,
                          int32_t milliseconds) {
  struct pollfd ready = {descriptor, POLLIN, 0};
  int count = poll(&ready, 1, milliseconds);
  if (count <= 0) {
    return count == 0 ? 0 : -errno;
  }
  ssize_t got = read(descriptor, buffer, capacity);
  return got >= 0 ? (int32_t)got : -errno;
}

tern_tty_modes tern_tty_modes_of(int32_t descriptor) {
  tern_tty_modes modes = {0, 0, 0, 0, 0};
  struct termios current;
  if (tcgetattr(descriptor, &current) != 0) {
    modes.code = errno;
    return modes;
  }
  modes.input = current.c_iflag;
  modes.output = current.c_oflag;
  modes.control = current.c_cflag;
  modes.local = current.c_lflag;
  return modes;
}

#endif

#if defined(TERN_TTY_WINDOWS)

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Weverything"
#define WIN32_LEAN_AND_MEAN
#include <fcntl.h>
#include <io.h>
#include <limits.h>
#include <windows.h>
#pragma clang diagnostic pop

static HANDLE tern_tty_input = INVALID_HANDLE_VALUE;
static HANDLE tern_tty_output = INVALID_HANDLE_VALUE;
static DWORD tern_tty_saved_input_mode;
static DWORD tern_tty_saved_output_mode;
static UINT tern_tty_saved_code_page;
static _Atomic(HANDLE) tern_tty_wake_event = NULL;
static bool tern_tty_exit_handler_added = false;
static LPTOP_LEVEL_EXCEPTION_FILTER tern_tty_previous_filter = NULL;
// A high surrogate the last console read ended on.
static uint16_t tern_tty_held = 0;

static HANDLE tern_tty_handle(int32_t descriptor) {
  intptr_t handle = _get_osfhandle(descriptor);
  return (HANDLE)handle;
}

static int tern_tty_write_all(HANDLE handle, const uint8_t *bytes, size_t count) {
  size_t offset = 0;
  while (offset < count) {
    size_t left = count - offset;
    DWORD chunk = left > 0x40000000 ? 0x40000000 : (DWORD)left;
    DWORD written = 0;
    if (!WriteFile(handle, bytes + offset, chunk, &written, NULL)) {
      return (int)GetLastError();
    }
    offset += written;
  }
  return 0;
}

static void tern_tty_restore_now(void) {
  if (atomic_exchange(&tern_tty_armed, 0) == 0) {
    return;
  }
  const tern_tty_resets_buffer *resets = tern_tty_published_resets();
  (void)tern_tty_write_all(tern_tty_output, resets->bytes, resets->count);
  (void)SetConsoleMode(tern_tty_input, tern_tty_saved_input_mode);
  (void)SetConsoleMode(tern_tty_output, tern_tty_saved_output_mode);
  (void)SetConsoleOutputCP(tern_tty_saved_code_page);
}

// Runs on a thread of its own for Ctrl-C, Ctrl-Break, closing the console, logoff and
// shutdown. After Ctrl-C or Ctrl-Break it ends the process itself, as the system's default
// handler would, so a handler the program set earlier that returns TRUE cannot keep it
// running with the console cooked and nothing armed. For the others it returns FALSE, so
// the next handler goes on: the system ends the process after closing the console whatever
// the handlers return, and logoff and shutdown reach only services, which have no console.
static BOOL WINAPI tern_tty_on_control(DWORD event) {
  tern_tty_restore_now();
  if (event == CTRL_C_EVENT || event == CTRL_BREAK_EVENT) {
    ExitProcess(STATUS_CONTROL_C_EXIT);
  }
  return FALSE;
}

static LONG WINAPI tern_tty_on_exception(EXCEPTION_POINTERS *exception) {
  tern_tty_restore_now();
  if (tern_tty_previous_filter != NULL) {
    return tern_tty_previous_filter(exception);
  }
  return EXCEPTION_CONTINUE_SEARCH;
}

static void tern_tty_on_exit(void) { tern_tty_restore_now(); }

static void tern_tty_put_back_handlers(void) {
  (void)SetConsoleCtrlHandler(tern_tty_on_control, FALSE);
  (void)SetUnhandledExceptionFilter(tern_tty_previous_filter);
  tern_tty_previous_filter = NULL;
}

static tern_tty_open_result tern_tty_open_failed(tern_tty_open_outcome outcome, int code) {
  atomic_store(&tern_tty_owned, 0);
  tern_tty_open_result result = {outcome, code};
  return result;
}

tern_tty_open_result tern_tty_open(int32_t input, int32_t output) {
  int unowned = 0;
  if (!atomic_compare_exchange_strong(&tern_tty_owned, &unowned, 1)) {
    tern_tty_open_result result = {tern_tty_open_in_use, 0};
    return result;
  }
  HANDLE in = tern_tty_handle(input);
  HANDLE out = tern_tty_handle(output);
  DWORD input_mode = 0;
  DWORD output_mode = 0;
  if (in == INVALID_HANDLE_VALUE || out == INVALID_HANDLE_VALUE ||
      !GetConsoleMode(in, &input_mode) || !GetConsoleMode(out, &output_mode)) {
    return tern_tty_open_failed(tern_tty_open_not_a_terminal, 0);
  }
  HANDLE event = atomic_load(&tern_tty_wake_event);
  if (event == NULL) {
    // Made once and never closed, so a wake from another thread never meets a closed
    // handle. Auto-reset: wakes before one read count once.
    event = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (event == NULL) {
      return tern_tty_open_failed(tern_tty_open_wake_failed, (int)GetLastError());
    }
    atomic_store(&tern_tty_wake_event, event);
  } else {
    (void)ResetEvent(event);
  }
  tern_tty_input = in;
  tern_tty_output = out;
  tern_tty_saved_input_mode = input_mode;
  tern_tty_saved_output_mode = output_mode;
  tern_tty_saved_code_page = GetConsoleOutputCP();
  tern_tty_held = 0;
  tern_tty_clear_resets();
  if (!tern_tty_exit_handler_added) {
    tern_tty_exit_handler_added = atexit(tern_tty_on_exit) == 0;
  }
  (void)SetConsoleCtrlHandler(tern_tty_on_control, TRUE);
  tern_tty_previous_filter = SetUnhandledExceptionFilter(tern_tty_on_exception);
  atomic_store(&tern_tty_armed, 1);
  int code = 0;
  DWORD raw_input =
      (input_mode & ~(DWORD)(ENABLE_LINE_INPUT | ENABLE_ECHO_INPUT | ENABLE_PROCESSED_INPUT)) |
      ENABLE_VIRTUAL_TERMINAL_INPUT;
  DWORD raw_output =
      output_mode | ENABLE_PROCESSED_OUTPUT | ENABLE_VIRTUAL_TERMINAL_PROCESSING;
  if (code == 0 && (!SetConsoleMode(in, raw_input) || !SetConsoleMode(out, raw_output) ||
                    !SetConsoleOutputCP(CP_UTF8))) {
    code = (int)GetLastError();
  }
  if (code != 0) {
    atomic_store(&tern_tty_armed, 0);
    (void)SetConsoleMode(in, input_mode);
    (void)SetConsoleMode(out, output_mode);
    (void)SetConsoleOutputCP(tern_tty_saved_code_page);
    tern_tty_put_back_handlers();
    return tern_tty_open_failed(tern_tty_open_raw_mode_failed, code);
  }
  tern_tty_open_result result = {tern_tty_open_done, 0};
  return result;
}

tern_tty_close_result tern_tty_close(void) {
  tern_tty_close_result result = {tern_tty_close_done, 0};
  if (atomic_load(&tern_tty_owned) == 0) {
    return result;
  }
  // Disarmed only once the console is back, so a control event or a crash in between
  // still restores it, writing the resets a second time: see the POSIX close for what the
  // second kitty pop can do and why it is kept.
  if (atomic_load(&tern_tty_armed) != 0) {
    const tern_tty_resets_buffer *resets = tern_tty_published_resets();
    int code = tern_tty_write_all(tern_tty_output, resets->bytes, resets->count);
    if (code != 0) {
      result.outcome = tern_tty_close_write_failed;
      result.code = code;
    }
    if (!SetConsoleMode(tern_tty_input, tern_tty_saved_input_mode) ||
        !SetConsoleMode(tern_tty_output, tern_tty_saved_output_mode) ||
        !SetConsoleOutputCP(tern_tty_saved_code_page)) {
      result.outcome = tern_tty_close_restore_failed;
      result.code = (int)GetLastError();
    }
    atomic_store(&tern_tty_armed, 0);
  }
  tern_tty_put_back_handlers();
  atomic_store(&tern_tty_owned, 0);
  return result;
}

// Whether the console holds a key that types text or a key the terminal sends a sequence
// for; key-ups, modifiers alone, the mouse, focus and resizes do not count.
static bool tern_tty_key_ready(HANDLE input) {
  INPUT_RECORD records[64];
  DWORD count = 0;
  if (!PeekConsoleInputW(input, records, 64, &count)) {
    return true;
  }
  for (DWORD index = 0; index < count; index += 1) {
    if (records[index].EventType != KEY_EVENT) {
      continue;
    }
    KEY_EVENT_RECORD key = records[index].Event.KeyEvent;
    if (!key.bKeyDown) {
      continue;
    }
    WORD code = key.wVirtualKeyCode;
    if (key.uChar.UnicodeChar != 0 || code == 0x08 || code == 0x09 || code == 0x0D ||
        code == 0x1B || (code >= 0x20 && code <= 0x28) || code == 0x2D || code == 0x2E ||
        (code >= 0x70 && code <= 0x87)) {
      return true;
    }
  }
  // Nothing but events that are not text: take them, so the next wait does not end on
  // them again.
  if (count > 0) {
    (void)ReadConsoleInputW(input, records, count, &count);
  }
  return false;
}

tern_tty_read_result tern_tty_read(int32_t input, size_t capacity, uint8_t *buffer,
                                   int32_t milliseconds) {
  tern_tty_read_result result = {tern_tty_read_timed_out, 0, 0};
  HANDLE in = tern_tty_handle(input);
  HANDLE waits[2] = {in, atomic_load(&tern_tty_wake_event)};
  DWORD count = waits[1] != NULL ? 2 : 1;
  DWORD waited = WaitForMultipleObjects(count, waits, FALSE,
                                        milliseconds < 0 ? INFINITE : (DWORD)milliseconds);
  if (waited == WAIT_OBJECT_0 + 1) {
    result.outcome = tern_tty_read_woken;
    return result;
  }
  if (waited == WAIT_TIMEOUT) {
    return result;
  }
  if (waited != WAIT_OBJECT_0) {
    result.outcome = tern_tty_read_failed;
    result.code = (int)GetLastError();
    return result;
  }
  if (!tern_tty_key_ready(in)) {
    return result;
  }
  WCHAR units[2048];
  size_t room = capacity / 3;
  room = room > 1 ? room - 1 : 1;
  if (room > 2048) {
    room = 2048;
  }
  DWORD got = 0;
  if (!ReadConsoleW(in, units, (DWORD)room, &got, NULL)) {
    DWORD error = GetLastError();
    if (error == ERROR_BROKEN_PIPE || error == ERROR_HANDLE_EOF) {
      result.outcome = tern_tty_read_closed;
    } else {
      result.outcome = tern_tty_read_failed;
      result.code = (int)error;
    }
    return result;
  }
  tern_tty_utf8_result text = tern_tty_utf16_to_utf8(tern_tty_held, got, (const uint16_t *)units,
                                                     capacity, buffer);
  tern_tty_held = text.held;
  if (text.count > 0) {
    result.outcome = tern_tty_read_bytes;
    result.count = text.count;
  }
  return result;
}

int32_t tern_tty_write(int32_t descriptor, size_t count, const uint8_t *bytes) {
  HANDLE handle = tern_tty_handle(descriptor);
  if (handle == INVALID_HANDLE_VALUE) {
    return (int32_t)GetLastError();
  }
  return tern_tty_write_all(handle, bytes, count);
}

void tern_tty_wake(void) {
  HANDLE event = atomic_load(&tern_tty_wake_event);
  if (event != NULL) {
    (void)SetEvent(event);
  }
}

tern_tty_window tern_tty_size(int32_t output) {
  tern_tty_window window = {0, 0};
  CONSOLE_SCREEN_BUFFER_INFO info;
  if (GetConsoleScreenBufferInfo(tern_tty_handle(output), &info)) {
    window.columns = info.srWindow.Right - info.srWindow.Left + 1;
    window.rows = info.srWindow.Bottom - info.srWindow.Top + 1;
  }
  return window;
}

int32_t tern_tty_is_terminal(int32_t descriptor) {
  HANDLE handle = tern_tty_handle(descriptor);
  DWORD mode = 0;
  return handle != INVALID_HANDLE_VALUE && GetConsoleMode(handle, &mode) ? 1 : 0;
}

// The C runtime's code for a system error an open gives, as its own opens map them.
static int tern_tty_errno_of(DWORD error) {
  switch (error) {
  case ERROR_FILE_NOT_FOUND:
  case ERROR_PATH_NOT_FOUND:
  case ERROR_INVALID_DRIVE:
  case ERROR_BAD_NETPATH:
  case ERROR_BAD_NET_NAME:
  case ERROR_BAD_PATHNAME:
  case ERROR_FILENAME_EXCED_RANGE:
    return ENOENT;
  case ERROR_TOO_MANY_OPEN_FILES:
    return EMFILE;
  case ERROR_ACCESS_DENIED:
  case ERROR_SHARING_VIOLATION:
  case ERROR_LOCK_VIOLATION:
  case ERROR_WRITE_PROTECT:
  case ERROR_NETWORK_ACCESS_DENIED:
    return EACCES;
  case ERROR_NOT_ENOUGH_MEMORY:
  case ERROR_OUTOFMEMORY:
    return ENOMEM;
  case ERROR_DISK_FULL:
    return ENOSPC;
  case ERROR_FILE_EXISTS:
  case ERROR_ALREADY_EXISTS:
    return EEXIST;
  default:
    return EINVAL;
  }
}

int32_t tern_tty_open_append(size_t count, const uint8_t *path) {
  // The longest path Windows takes, in UTF-16 units, with room for the NUL.
  static const size_t longest = 32767;
  if (memchr(path, 0, count) != NULL) {
    return -EINVAL;
  }
  if (count > longest * 3 || count > INT_MAX) {
    return -ENAMETOOLONG;
  }
  int units = 0;
  if (count > 0) {
    units = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, (const char *)path, (int)count,
                                NULL, 0);
    if (units <= 0) {
      return -EINVAL;
    }
  }
  if ((size_t)units >= longest) {
    return -ENAMETOOLONG;
  }
  WCHAR *wide = calloc((size_t)units + 1, sizeof(WCHAR));
  if (wide == NULL) {
    return -ENOMEM;
  }
  if (count > 0) {
    (void)MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, (const char *)path, (int)count,
                              wide, units);
  }
  // `FILE_APPEND_DATA` without `FILE_WRITE_DATA` makes the system put every write at the
  // end, as `O_APPEND` does; the C runtime's `_O_APPEND` only seeks inside its own
  // `_write`, which `WriteFile` on the handle skips. No security attributes: the handle is
  // not inherited.
  HANDLE file = CreateFileW(wide, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL,
                            OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
  DWORD error = GetLastError();
  free(wide);
  if (file == INVALID_HANDLE_VALUE) {
    return -tern_tty_errno_of(error);
  }
  int descriptor = _open_osfhandle((intptr_t)file, _O_APPEND | _O_WRONLY | _O_BINARY);
  if (descriptor < 0) {
    int code = errno;
    (void)CloseHandle(file);
    return -code;
  }
  return descriptor;
}

int32_t tern_tty_close_descriptor(int32_t descriptor) {
  return _close(descriptor) == 0 ? 0 : errno;
}

#endif
