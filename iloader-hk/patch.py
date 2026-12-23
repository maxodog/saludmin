# Activa HealthKit en el App ID cuando la app pide leer Salud.
import pathlib, sys

f = pathlib.Path(sys.argv[1]) / "src/sideload/sideloader.rs"
src = f.read_text(encoding="utf-8")
anchor = "            if increased_memory_limit {\n"
assert src.count(anchor) == 1, "No se encontró el punto de inserción"
add = '''            if app.bundle.app_info.contains_key("NSHealthShareUsageDescription") {
                info!("Activando HealthKit");
                let mut features = plist::Dictionary::new();
                features.insert("HK421J6T7P".to_string(), plist::Value::Boolean(true));
                self.dev_session
                    .update_app_id(&team, app_id, features, None)
                    .await
                    .context("No se pudo activar HealthKit")?;
            }

'''
f.write_text(src.replace(anchor, add + anchor), encoding="utf-8", newline="\n")
print("Parche HealthKit aplicado")
