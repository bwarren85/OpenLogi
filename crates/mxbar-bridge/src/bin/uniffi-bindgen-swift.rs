//! Generates MXBar's Swift sources, C header and XCFramework modulemap from
//! the compiled bridge library.

fn main() {
    uniffi::uniffi_bindgen_swift();
}
