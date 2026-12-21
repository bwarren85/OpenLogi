//! Prints what the agent reports for every paired device: the identity fields
//! MXBar matches on. Connects like the app, so it follows `OPENLOGI_PROFILE`.
//!
//! `cargo run -p mxbar-bridge --example dump_inventory`

use openlogi_ipc::ClientKind;
use openlogi_ipc::client::{Observer, connect_as};

#[tokio::main(flavor = "current_thread")]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let client = connect_as(ClientKind::Gui).await?;
    let mut observer = Observer::state(client);
    let observation = loop {
        if let Some(observation) = observer.next().await? {
            break observation;
        }
    };
    for entry in &observation.snapshot.inventory {
        let receiver = &entry.receiver;
        println!(
            "receiver {:?} pid {:#06x}",
            receiver.name, receiver.product_id
        );
        for device in &entry.paired {
            let model = device.model_info.as_ref();
            println!(
                "  slot {} codename {:?} wpid {:?} online {} model_ids {:04x?} extended {:?}",
                device.slot,
                device.codename,
                device.wpid.map(|pid| format!("{pid:#06x}")),
                device.online,
                model.map(|info| info.model_ids),
                model.map(|info| info.extended_model_id),
            );
        }
    }
    Ok(())
}
