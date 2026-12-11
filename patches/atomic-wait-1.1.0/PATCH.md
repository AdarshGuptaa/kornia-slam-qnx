# atomic-wait 1.1.0 — QNX 8 backend

Original source: `atomic-wait 1.1.0` from crates.io.

Change: add a `target_os = "qnx"` module (`src/qnx.rs`) and select it in
`src/lib.rs`. The crate has backends for Linux/Android (futex), macOS,
Windows and FreeBSD, but no QNX backend, so a QNX build fails with:

```
error[E0433]: cannot find module or crate `platform` in this scope
```

The QNX module waits by spinning on the atomic value. `atomic-wait` is used by
`spindle` (pulled in by `faer`) to park worker threads. The wake functions are
no-ops because the waiter polls.

This is a deliberately small demo fallback, not a production scheduler. It is
correct but can burn CPU while workers are idle. A production port should use
a blocking QNX primitive (POSIX condvar, or a QNX-specific wait if available).
