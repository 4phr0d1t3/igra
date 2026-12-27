# Igra

App para iPhone que acompaña juegos de mesa: banco (tipo Monopoly), recursos (tipo Catan) y hoja de detective (tipo Clue). Primero para iOS, desarrollada desde Windows. Hermana de Tally, Sentei y Surca (`4phr0d1t3/tally`, `sentei`, `surca`): misma estructura, mismo diseño y mismas reglas.

## Cómo trabajar con el usuario

- Responde en español, simple, conciso y preciso. Habla poco. Paso a paso.
- Ya sabe C y está aprendiendo Rust.
- Filosofía: código rápido, portable y sin desperdicio. Usa el mínimo de dependencias y mide antes de optimizar.
- Quiere componentes de Apple, no "cosas propias".
- Sin emojis en las respuestas.
- No repetir un mensaje o una propuesta ya dicha, ni preguntar lo que ya contestó.
- Cuando pide varios cambios: numerarlos, repetirlos para que los confirme y luego hacerlos.
- Al terminar cada fase, actualizar este archivo: una sesión nueva debe poder continuar solo con leerlo.
- No hacer commit ni push por cada cambio: juntarlos y desplegar **solo cuando diga "despliega"**. Desplegar es hacer push a la rama `S`, la principal, y correr el workflow con "upload". El workflow corre solo a mano, nunca con cada push.
- **Una sola corrida por despliegue, directo con "upload"**. Nunca correr el workflow para "revisar", ni relanzar o cancelar una corrida en cola, sin que el usuario lo pida: cada una gasta minutos de macOS.
- Si `MARKETING_VERSION` ya está aprobada o publicada, subirla antes de desplegar.
- Solo prueba en el iPhone Duo: cuidar también el diseño del iPhone normal, vertical y horizontal.

## Estado (26 de diciembre de 2026)

- Datos y lógica en Rust: listos, con pruebas y `clippy`.
- Pantallas en SwiftUI de los tres tipos de juego, Historial y Ajustes: escritas. **Aún no se han compilado** en Xcode ni probado en un iPhone (solo se revisó la sintaxis, los nombres del puente y las traducciones).
- El ícono (`ios/icon/igra.svg`): cuatro cuadrantes en colores de fichas, con el cruce curvo: dado con 3 (azul), hexágonos (amarillo), lupa con huella (rojo) y billetes (verde); lo eligió el usuario. Capas de `AppIcon.icon`, de arriba abajo: `pieces` (de cristal, todas del mismo blanco puro) y `quadrants` (plana). Los SVG llevan solo trazos ya girados y con sus huecos, sin `clipPath` ni `transform`. El `icon.json` está escrito a mano, como en Surca; `AppIcon-1024.png` se exporta del SVG, en RGB sin transparencia. Falta verlo en el iPhone en sus cuatro modos.
- Falta en Apple: Bundle ID `io.github.4phr0d1t3.igra`, perfil "Igra App Store", la app en App Store Connect y las 4 propinas. Falta en GitHub: los 4 secretos (`IOS_P12_BASE64`, `IOS_P12_PASSWORD`, `IOS_PROFILE_BASE64`, `ASC_KEY_P8`), los de Surca con el perfil de Igra.
- Las traducciones nuevas no las ha revisado un nativo.

## Nombre

- Repo, módulo de Swift y nombre bajo el ícono: Igra. En la App Store: "Igra Helper".
- Igra (игра) es "juego" en varios idiomas eslavos.
- Regla de los nombres: el corto y el que aclara, de 2 sílabas cada uno (Money Tally, Sentei Photos).

## Decisiones

- **Menú**: partida actual, historial y ajustes, que pidió el usuario.
- **Sin marcas**: Monopoly, Clue y Catan son marcas registradas. En la app y en la tienda se dice Dinero, Recursos y Detective; los sospechosos se llaman por el color de su ficha.
- **Una partida a la vez**. Una terminada se puede continuar si no hay otra.
- **Una partida es solo sus jugadas**, en orden: saldos y hoja se calculan de ellas. Así se puede deshacer y ver una partida jugada por jugada.
- **El banco nunca se acaba**; un jugador no puede dar lo que no tiene.
- **Por ahora, un solo iPhone** lleva la partida. Pasar dinero acercando iPhones es la fase siguiente (abajo).

## Pasar dinero entre iPhones (pendiente)

- El usuario quiere hacerlo con el gesto de acercar los iPhones, sin Wi-Fi.
- Apple no abre el NFC directo entre iPhones a apps así. Opción: Bluetooth (Multipeer Connectivity) más la distancia por UWB (Nearby Interaction); los iPhone sin UWB tocarían el nombre en la pantalla.
- Falta saber qué modelos de iPhone usan sus jugadores.
- Un jugador es el banco: su iPhone guarda la partida, y los otros le piden los movimientos.

## Stack

- **Rust** para los datos y la lógica (`core/` y `ffi/`); **SwiftUI** para la interfaz; **UniFFI** como puente.
- **Almacenamiento**: el de Tally, archivos binarios de slots de 32 bytes, sin dependencias. Los textos van en `texts.igr`, de largo variable.
- **Compilar para iOS**: GitHub Actions con la imagen `xcode-27`, solo a mano.
- Bundle ID `io.github.4phr0d1t3.igra`, Team `3F58P9B34B`.
- **Idiomas**: los 9 de Tally. Cada texto nuevo se agrega en todos.

## Estructura

- `core/`: datos y lógica. Sin UI y sin dependencias en tiempo de ejecución. Cada módulo documenta sus bytes.
  - `store.rs`, `table.rs`, `texts.rs`, `backup.rs`: los de Surca, con otras marcas.
  - `game.rs`: partidas (`games.igr`, `IGRG`) y jugadores (`players.igr`, `IGRP`). El asiento 0 es el usuario; los demás, en orden de turno.
  - `play.rs`: jugadas, un `plays-<partida>.igr` por partida (`IGRL`). `joined` une las que se hacen juntas (los dos lados de un intercambio).
  - `purse.rs`: lo que tiene cada jugador.
  - `cards.rs`: la hoja de detective y sus deducciones (el método de números). Una prueba reparte 300 partidas al azar y revisa que nunca deduzca algo falso.
  - `settings.rs`: color de la app y bloqueo (`settings.igr`, `IGRC`).
- `ffi/`: lo que ve Swift: `Shelf`. No tiene reloj: Swift dice la hora. `shelf.rs` (partidas), `plays.rs` (listar y deshacer), `purses.rs` (dinero y recursos), `detective.rs`, `backup.rs`, `preferences.rs`. `tests/session.rs`: partidas completas.
- `ios/Sources/`: `Store` (envuelve a `Shelf`), `Root` (pestañas y riel del Duo, los de Surca), `GameView` (partida actual), `CardsView` (hoja y sugerencias), `Forms` (partida nueva, movimiento, nota), `HistoryView`, `Names` (textos y símbolos de los números de Rust), y `SettingsView`, `LockView`, `TipsView`, `DataView` y `Look`, los de Surca.

## Reglas

- **Formato del archivo**: los campos nuevos van en bytes reservados, con 0 como default; cambiar el layout implica subir `VERSION` y escribir una migración.
- **Diseño**: componentes nativos, colores del sistema, modo oscuro y Duo. Guardar en verde, eliminar en rojo con confirmación; el color de la app es solo para elegir y navegar.
- **Calidad**: `cargo fmt` y `cargo clippy --all-targets -- -W clippy::pedantic` sin warnings. Antes de entregar, `cargo build --release` y `cargo test`.

## Comandos

```
cargo test
cargo clippy --all-targets -- -W clippy::pedantic
cargo build --release
cargo bench -p igra-core
```

## Plan de la 1.0

1. ✅ Datos y lógica en Rust.
2. (Falta compilar y probar) Pantallas en un solo iPhone.
3. ✅ Ícono, en capas (falta verlo en el iPhone).
4. Pasar dinero entre iPhones.
5. Publicar: textos en 9 idiomas, propinas y capturas.

Ideas: nombres de cartas editables (cada edición cambia), más tipos de juego (marcador de puntos).
