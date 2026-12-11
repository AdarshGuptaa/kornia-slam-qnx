# atomic-wait 1.1.0 — QNX 8 backend

Original source: `atomic-wait 1.1.0` from crates.io.

Change: add a `target_os = "qnx"` module (`src/qnx.rs`) and select it in
`src/lib.rs`. The crate has backends for Linux/Android (futex), macOS,
Windows and FreeBSD, but no QNX backend, so a QNX build fails with:

```
error[E0433]: cannot find module or crate `platform` in this scope
```

The QNX module waits by spinning on the atomic value. This is safe because the
only user in this dependency graph is random-state reseeding, whose critical
section is very short. The wake functions are no-ops because the waiter polls.

This is a deliberately small fallback, not a general-purpose QNX futex.
