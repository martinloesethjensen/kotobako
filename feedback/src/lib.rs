//! The feedback endpoint. `report`, `issue`, `app` and `store` build and test natively; the Worker glue
//! is wasm32 only.

pub mod app;
pub mod issue;
pub mod report;
pub mod store;

#[cfg(target_arch = "wasm32")]
mod worker_glue;
