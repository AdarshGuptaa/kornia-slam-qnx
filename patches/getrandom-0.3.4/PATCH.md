# getrandom 0.3.4 — QNX 8 backend

Original source: `getrandom 0.3.4` from crates.io.

Change: add `target_os = "qnx"` to the `use_file` backend selection in
`src/backends.rs`. QNX 8 has `/dev/urandom`, and upstream `getrandom 0.4.4`
already lists QNX in exactly this branch. Without the patch, `getrandom`
fails with:

```
error: target is not supported. You may need to define a custom backend
```

Only the one cfg line is changed; no other code is modified. See
`PORTING.md` for the build that exposed it.
