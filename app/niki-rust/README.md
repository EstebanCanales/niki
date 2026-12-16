# Niki, native Rust companion

This folder is the clean native desktop migration path for Niki.

- UI: Iced, compiled from Rust.
- Network: `reqwest` calls Niki's local backend only.
- Runtime: Hermes is reached through the backend; the desktop app never calls a model provider directly.
- Authentication: intentionally absent from this first companion path.

The app defaults to `http://127.0.0.1:8000`. When it is unavailable it shows the exact local recovery command instead of inventing a reply.

```sh
cargo test
cargo build --release
```

Neither command starts the backend or frontend services.
