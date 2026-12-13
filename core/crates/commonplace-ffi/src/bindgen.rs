//! Generate Kotlin bindings from the built native library (apps/android/build.ps1).

fn main() {
    uniffi::uniffi_bindgen_main();
}
