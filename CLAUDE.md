# Igra

App para iPhone que acompaña juegos de mesa: banco (tipo Monopoly), recursos (tipo Catan) y hoja de detective (tipo Clue). Primero para iOS, desarrollada desde Windows. Hermana de Tally, Sentei y Surca (`4phr0d1t3/tally`, `sentei`, `surca`): misma estructura, mismo diseño y mismas reglas.

## Cómo trabajar con el usuario

- **No agregar pantallas, botones ni funciones que no haya pedido**: proponerlos y esperar su respuesta.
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

## Estado (1 de enero de 2027)

- Datos y lógica en Rust: listos, con pruebas y `clippy`.
- Pantallas en SwiftUI de los tres tipos de juego, Historial y Ajustes: escritas. Compilan en Xcode 27 y la 1.0.0 (build 1) se subió a TestFlight el 27 de diciembre de 2026.
- Build 2 (desplegado el 27 de diciembre de 2026), a petición del usuario: cobrar, pagar e intercambiar acercando iPhones; tablero clásico con compra, renta, casas, hipotecas, subastas, tarjeta de la cárcel y bancarrota; construir, puntos, ladrón y cambio con el banco en Recursos; ganador de cada partida; emojis de Apple en los recursos, íconos de tipo de juego nuevos, hoja de detective con casillas de 44 puntos que se marcan al tocarlas y la sugerencia escrita en la misma hoja, jugadores en tarjetas (dos columnas donde caben) y el menú "Más" en la columna del Duo. La conexión y los tratos se probaron en Linux, con el Swift oficial y módulos falsos de Apple; compila en Xcode 27 y se subió a TestFlight; **falta probar con 2 iPhones**.
- Build 3 (desplegado el 27 de diciembre de 2026): en Dinero mandan las propiedades, no las cantidades, y toda transacción se hace acercando los iPhones, también con el banco. Compila en Xcode 27 y se subió a TestFlight; falta probarlo con 2 iPhones.
- Build 4 (desplegado el 27 de diciembre de 2026): se quitó la pantalla "Conectar iPhones", que el usuario no pidió; los demás entran acercando su iPhone. Y en Recursos: comprar, cambiar con el banco y robar son acercando los iPhones, y las cartas de los demás son secretas. En Detective: conteo de cartas conocidas y el ojo. Compila en Xcode 27 y se subió a TestFlight; falta probarlo con 2 iPhones.
- Build 5 (desplegado el 27 de diciembre de 2026), a petición del usuario: tocar una propiedad abre su tarjeta, sin cobrar; "Cobrar renta" es un botón, en la tarjeta pequeña y dentro; nombres originales de las propiedades; varias casas en un solo pago; la tarjeta de la cárcel, entre las propiedades; partidas sin nombre; y los iPhones se acercan a 8 cm. Y para tocar menos: los juegos en recuadros al abrir, sin "Siguiente", dar cartas tocando el recurso, comprar en Recursos desde la partida, la sugerencia de Detective con segmentos, casillas redondas en vez de switches y el dado con 3. Compila en Xcode 27 y se subió a TestFlight; falta probarlo con 2 iPhones.
- Build 6 (desplegado el 27 de diciembre de 2026): la hoja de detective ya no tiene columna para el usuario, sus cartas llevan una línea completa y las marcas automáticas son más claras. En Dinero: cobros fijos con un toque, reparaciones calculadas e interés al recibir una propiedad hipotecada. Lo pidió. Se quitó el bloqueo con Face ID: no hace falta, no volver a ponerlo. Y lo del usuario arriba y en grande, la página de cada jugador, los cobros fijos sin que el banco acepte y el motivo de cada pago en el historial. Compila en Xcode 27 y se subió a TestFlight; falta probarlo con 2 iPhones.
- Build 7 (desplegado el 27 de diciembre de 2026): la hoja de detective ya no se mueve al tocarla. Compila en Xcode 27 y se subió a TestFlight; falta verlo en el iPhone.
- Build 8 (desplegado el 27 de diciembre de 2026), a petición del usuario: en la hoja de detective, el primer toque pone ✕, el rumor se escribe en su propio formulario, y la hoja es una cuadrícula como la de papel, con iniciales, el color de cada jugador y los números junto a las marcas; en Dinero, cada quien tiene su ficha. Los iPhones con builds anteriores no se conectan con este. Compila en Xcode 27 y se subió a TestFlight; falta verlo en el iPhone.
- Build 9 (cancelado en cola el 27 de diciembre de 2026, no llegó a TestFlight; todo lo suyo va en el 10), a petición del usuario: las fichas de Dinero, sin el círculo verde; en Detective, las cartas que sobran con 4 o 5 jugadores pueden estar en los cuartos, con su columna "Mesa"; y el banco de Dinero, como una lista, sin la fila "For": lo de quien no tiene iPhone se hace desde su página, también en Recursos.
- Build 10 (desplegado el 27 de diciembre de 2026), a petición del usuario: en Detective, uno configura la partida y los demás la reciben con "Unirse a una partida". Los iPhones con builds anteriores no se conectan con este. Compila en Xcode 27 y se subió a TestFlight; falta verlo en el iPhone y probarlo con 2.
- Build 11 (subido a TestFlight por otra sesión el 31 de diciembre de 2026, y su código revertido en `S`): colores legibles en modo claro, Reducir movimiento y formularios que preguntan antes de perder cambios (commit `b7e8112`). El 12 no lo incluye.
- Build 12 (desplegado el 31 de diciembre de 2026), a petición del usuario: en Recursos, siluetas propias en vez de emojis, la tarjeta con solo icono y número, y la página reordenada; y el texto de los botones, en negro o blanco para que se lea. Compila en Xcode 27 y se subió a TestFlight; falta verlo en el iPhone.
- Build 13 (desplegado el 31 de diciembre de 2026), a petición del usuario: los tratos de Recursos se hacen tocando recuadros grandes, con el trato completo abajo, y los formularios de toda la app llevan ✓ y ✕ en vez de texto, en la franja del Duo. En Dinero: Comprar e Intercambiar arriba de las propiedades, tarjetas con el bloque de color como la del juego, y comprar, intercambiar y construir tocando recuadros. En Detective: tus cartas y el rumor en recuadros, con línea de color, siluetas de las armas e iconos de los cuartos. Compila en Xcode 27 y se subió a TestFlight, al cuarto intento; falta verlo en el iPhone, y ver en el Duo que la franja reciba los toques con una hoja abierta.
- Build 14 (desplegado el 31 de diciembre de 2026), a petición del usuario: el ladrón de Recursos en una sola página con sus pasos; los avisos de confirmación, siempre al centro; y confirmación en lo importante que se hacía con un solo toque. Los iPhones con builds anteriores no se conectan con este. Compila en Xcode 27 y se subió a TestFlight; falta verlo en el iPhone.
- Build 15 (desplegado el 1 de enero de 2027), a petición del usuario: el mismo diseño en todas las pantallas: "Todas las propiedades" y la página de cada jugador, con los recuadros de Comprar; los jugadores se eligen en recuadros, también al unirse; "New transfer" se hace tocando, como Intercambiar; la renta y la subasta, con el bloque de color de la propiedad; y "Cartas y puntos", con las filas de Construir. También en Dinero: comprar casas en un renglón con un icono por casa, las acciones de una propiedad y de la cárcel con las filas del banco, "Otra cantidad" con el recuadro de dinero, e iconos en vez de palabras. Probado en Linux; falta confirmar que compiló en Xcode y se subió, y verlo en el iPhone.
- El build 4 está en la revisión beta de Apple, para el grupo externo.
- El ícono (`ios/icon/igra.svg`): cuatro cuadrantes en colores de fichas, con el cruce curvo: dado con 3 (azul), hexágonos (amarillo), lupa con huella (rojo) y billetes (verde); lo eligió el usuario. Capas de `AppIcon.icon`, de arriba abajo: `pieces` (de cristal, todas del mismo blanco puro) y `quadrants` (plana). Los SVG llevan solo trazos ya girados y con sus huecos, sin `clipPath` ni `transform`. El `icon.json` está escrito a mano, como en Surca; `AppIcon-1024.png` se exporta del SVG, en RGB sin transparencia. Falta verlo en el iPhone en sus cuatro modos.
- Ya están el Bundle ID, el perfil "Igra App Store", la app en App Store Connect y los 4 secretos del repo (los mismos de Surca, con el perfil de Igra; dónde están los originales lo dice el `CLAUDE.md` de Tally). Faltan las 4 propinas.
- Las traducciones nuevas no las ha revisado un nativo.

## Nombre

- Repo, módulo de Swift y nombre bajo el ícono: Igra. En la App Store: "Igra Helper".
- Igra (игра) es "juego" en varios idiomas eslavos.
- Regla de los nombres: el corto y el que aclara, de 2 sílabas cada uno (Money Tally, Sentei Photos).

## Decisiones

- **Menú**: partida actual, historial y ajustes, que pidió el usuario.
- **Sin marcas**: Monopoly, Clue y Catan son marcas registradas. En la app y en la tienda se dice Dinero, Recursos y Detective; los sospechosos se llaman por el color de su ficha. **Excepción**: el usuario pidió los nombres originales de las propiedades (edición clásica de Estados Unidos), sabiendo que Apple o Hasbro pueden objetarlos. Antes de publicar en la App Store, preguntarle si se quedan. No ponerlos en capturas ni textos de la tienda.
- **Las partidas no tienen nombre**: se ve su tipo, y en Historial también jugadores y fecha.
- **Menos toques**, lo pidió el usuario: sin partida, la pantalla muestra los tres juegos en recuadros (`GamePicker`). Al proponer algo no hay "Siguiente": `proposes(_:ready:)` pone abajo una barra (`DealBar`) que ya espera el otro iPhone.
- **Lo del usuario, arriba y en grande** (`PlayerCards` con `large`). Tocar a otro jugador abre su página (`PlayerPage`): sus propiedades, o lo que ha construido, y "Intercambiar" con esa persona. Sus cartas de recursos no se ven. **Quien lleva la partida hace desde ahí lo de quien no tiene iPhone** (comprar, el banco, sus cartas y puntos); lo pidió el usuario: su propia pantalla es solo lo suyo, sin elegir "para quién".
- **En una lista, los botones sueltos van solos en su sección** (`looseRow`): junto a una fila con fondo, las esquinas salen cortadas. Y su ícono va con `ButtonLabel`, no con `Label`, que lo pinta del color de la app y no se ve en un botón relleno.
- **Texto de un botón relleno** (`onFill`, `Store.ink`): negro o blanco, el de más contraste sobre el color de la app; el sistema siempre pone blanco. El de guardar de la barra de arriba es del sistema. **En los de fondo tenue**, el texto va en `.primary`: con el color de la app no se lee en modo claro (el dorado da 1.5 de contraste; el mínimo es 4.5).
- **✓ y ✕ en vez de texto** en toda hoja (`SheetButtons`, con `formButtons`, `closeButton` y `proposes`), lo pidió el usuario: en el Duo, en la franja derecha, la ✓ arriba (bajo la hora) y la ✕ abajo; en los demás iPhone, en la barra de arriba. En una página abierta sobre otra (Construir), el iPhone normal no lleva ✕: ya tiene la flecha de volver. Si el trato se cierra acercando los iPhones no hay ✓; con el banco, en el iPhone que lleva la partida, la ✓ confirma.
- **Recuadros para elegir** (`Tiles.swift`, `choice(_:)`), en los tres juegos: tocar elige, y lo elegido lleva el borde y el fondo tenue del color de la app. Los jugadores también se eligen así (`SeatTiles`), nunca en un menú. En el rumor no llevan su color: es el mismo de los sospechosos, que salen en esa página.
- **Iconos en vez de palabras cuando se entienda**, lo pidió el usuario: casa y hotel en la tabla de rentas y en Reparaciones, la llave junto al número de tarjetas de la cárcel, y persona o banco en "Otra cantidad". Lo que dice el icono, VoiceOver lo lee. Las acciones (Cobrar renta, Construir, Vender, Usarla) y Cobrar/Pagar llevan palabra: solo con icono no queda claro qué hacen.
- **Confirmaciones con `.alert`**, nunca con `confirmationDialog`: desde iOS 26 ese sale pegado a la vista que lo abre, y en una página entera quedaba muy arriba o muy abajo (lo vio el usuario). El `alert` sale siempre al centro.
- **Qué se confirma** (`Nav.ask`, `Ask`, `AskAlert`), lo eligió el usuario: con una alerta que dice la acción y la cantidad, lo que se hace con un solo toque y nada más confirma. En el iPhone que lleva la partida, lo que es con el banco (`Tabletop.confirm`): comprar, hipotecar, levantar la hipoteca, vender casas, la tarjeta de la cárcel y construir en Recursos; en los demás, acercar el iPhone ya es confirmar. "Vendida", si quien ganó no tiene iPhone; cancelar la subasta y el ladrón; usar o mostrar una carta de desarrollo (también el caballero); Desconectar a todos y Salir de la partida; y Deshacer en Dinero y Recursos, que dice qué jugada se borra. **Sin confirmación, lo pidió: los cobros del banco** (Salida, impuestos, cárcel, reparaciones). Tampoco las marcas de Detective, las ofertas de la subasta ni el camino más largo y el ejército. Mientras una pregunta está en pantalla, las de otros iPhones esperan (`Nav.asking`).
- **Casillas redondas** (`.toggleStyle(.check)`) para elegir entre varias cosas; el switch del sistema solo en Ajustes.
- **Una partida a la vez**. Una terminada se puede continuar si no hay otra.
- **Una partida es solo sus jugadas**, en orden: saldos y hoja se calculan de ellas. Así se puede deshacer y ver una partida jugada por jugada.
- **El banco nunca se acaba**; un jugador no puede dar lo que no tiene.
- **Un iPhone lleva la partida** y es el banco; los demás se unen a él (abajo). Sin conectar a nadie, todo funciona en uno solo.
- **Los recursos son siluetas propias** (`ResourceIcon`, `Resource*.imageset`), lo pidió el usuario: blancas en modo oscuro y negras en modo claro, como las fichas. El ladrillo es el muro de 7: probó pilas de tres y prefirió el muro. En la tarjeta del jugador van solo icono y número, sin nombre (lo pidió); tampoco donde se eligen; VoiceOver los dice. Donde solo cabe texto (avisos e historial) va el nombre: "2 Madera". La huella de Detective es un dibujo propio, el del ícono: Apple reserva el símbolo de la huella para Touch ID.

## Pasar dinero entre iPhones

- Lo pidió el usuario: primero se marca cuánto, luego se acercan los iPhones y el otro acepta. Quería el NFC de pago; Apple no lo permite para un juego, así que eligió Bluetooth más distancia.
- `Wire.swift` (Network framework, `_igra._tcp`, también en `Info.plist`) conecta los iPhones directo por Wi-Fi, sin red ni internet y cifrado con CryptoKit. No se usa Multipeer Connectivity: Xcode 27 la declara obsoleta. El usuario no quiere Bluetooth ni tarjetas NFC: el gesto es el de compartir un contacto.
- `Tabletop.swift`: la partida entre iPhones. Nearby Interaction (UWB) dice cuál se acercó: 3 medidas seguidas a menos de 8 cm (`close` y `steady`), para que estar sentados lado a lado no cuente; lo pidió el usuario. Con menos distancia la medida ya no es de fiar. Sin UWB (los SE, el 16e) se toca el nombre.
- Todos hablan solo con el iPhone que lleva la partida; solo él cambia algo, con `Shelf.transfer`. Contesta el otro jugador; por el banco y por quien no tiene iPhone, contesta el que lleva la partida.
- Si uno cobra y el otro paga lo mismo a la vez, se hace una sola vez, sin preguntar. Si no es lo mismo, solo queda el primero.
- Toda partida se puede compartir desde que se crea, sin abrir nada (por eso iOS pide ahí el permiso de red local). El otro toca "Unirse a una partida", **acerca su iPhone** al que lleva la partida y elige su nombre: acercarlo es el permiso. Si no se puede medir la distancia, pide entrar y el que lleva la partida acepta. Los que ya entraron vuelven solos a su lugar; "Desconectar a todos" está en "Más". iOS corta la conexión cuando la app sale de la pantalla.
- Si cambian los mensajes (`Message`, `SharedGame`, `Setup`), subir `Radio.version`.
- Si falta el permiso de red local, la app lo dice y abre Configuración.
- **NameDrop** no se puede apagar desde la app (Apple no da cómo): cada quien lo apaga en Settings > General > AirDrop > "Bringing Devices Together".
- Por probar: si NameDrop sale al acercarlos, que el Duo tenga UWB y si medir la distancia exige el Bluetooth encendido.

- **Toda transacción es acercando los iPhones**; lo pidió el usuario. Con el banco, al iPhone que lleva la partida (`Pitch.to == .bank`), y ahí se acepta: comprar, construir, vender casas, hipotecar (`Job`), la carta de la cárcel y otras cantidades. Los nombres se tocan solo por quien no tiene iPhone, o en "Si no funciona, elige con quién".
- El iPhone que lleva la partida es el banco: lo suyo con el banco se hace ahí mismo, sin acercar nada.
- `CloseRows` (o `DealBar`, en una barra) y `Dealing` son la espera de acercar, en cualquier página; `Tabletop.withdraw(_:)` evita que una página que se va cancele la siguiente.

## Tablero clásico

- La partida abre con Comprar e Intercambiar y luego tus propiedades en tarjetas. **La tarjeta** (`BlockCard`), lo eligió el usuario tras comparar dibujos: arriba el bloque de color con el nombre, como la del juego; si tiene casas, a la izquierda y tras una línea, el mismo color más oscuro con el número y la casa, o el hotel de 4 ventanas (dibujo propio), en blanco, no en verde y rojo; abajo, el botón "Cobrar" con la renta en grande a la derecha. El azul oscuro es propio (`3D6BEF`): sobre el del sistema no se lee el blanco.
- **Comprar, Intercambiar, "Todas las propiedades" y la página de cada jugador** (`PlaceTiles`) usan recuadros de dos columnas con el bloque de color al lado (`SideTile`); las casas o el hotel van sobre ese bloque, más oscuro y más ancho, con el número y la casa en horizontal, como en la tarjeta (así lo quiere el usuario). Los nombres van en uno o dos renglones, nunca cortados con guion (`WholeWords`). En la renta y la subasta, el mismo recuadro a todo lo ancho (`large`), con la cantidad en grande. En Intercambiar, lo que das a la izquierda y lo que recibes a la derecha, con el dinero arriba y el trato completo en la barra de abajo.
- Tocar una propiedad abre su información, como la tarjeta del juego (`DeedCard`), con sus acciones. "Cobrar renta" (en la de otro, "Pagar renta") abre `RentView`, que ya espera el otro iPhone con la renta calculada. Escribir una cantidad es solo "Otra cantidad".
- Toda partida nueva de Dinero lo lleva: 28 propiedades con precios y rentas de la edición clásica (`estate.rs`) y sus nombres originales, sin traducir (`Site.titles`). Quien lleva la partida les puede cambiar el nombre para siempre.
- En una partida con tablero, el `resource` de un movimiento es: 0 dinero, 1 a 28 propiedades, 29 tarjeta de la cárcel. Así un trato mezcla todo y se deshace junto.
- Las partidas del build 1 no tienen tablero (`board` en 0): solo mueven dinero.
- Construir es por color (`HousesView`, `Shelf.build`, `Job.houses`): un recuadro por propiedad (`HouseTile`), con su bloque de color, el nombre y a la derecha 4 casas y el hotel, que se van llenando; lo eligió el usuario entre tres dibujos. Tocarlo pone una casa y el − la quita; un solo pago y una sola jugada, con el total en la barra de abajo. En blanco las que ya están, en el color de la app las nuevas (subrayadas con "Diferenciar sin color") y tenues, al 45% para que se vean (contraste de 3), las que faltan. El nombre va en un renglón cuando cabe, y no cambia de renglones cuando sale el −. Al subir una, las demás la siguen para quedar parejas. La app no lleva la cuenta de las 32 casas y 12 hoteles.
- Se construye parejo; una propiedad cuyo color tiene casas no se hipoteca ni cambia de dueño. El 10% al levantar la hipoteca se redondea hacia arriba.
- **El banco es una lista** (`BankRows`), lo eligió el usuario: una fila por cobro, con ícono de color y la cantidad a la derecha, y al final "Otra cantidad". Arriba, Comprar e Intercambiar (`DealButtons`).
- **Cobros con el banco** (`Fee`): Salida 200, impuestos 200 y 100, cárcel 50; y `RepairsView`, que cuenta casas y hoteles (40/115 o 25/100). Son los montos de la edición clásica. Se hacen con solo acercar los iPhones, sin que el banco acepte (lo pidió el usuario); el que lleva la partida revisa que la cantidad sea la correcta (`Fee.isRight`).
- **Motivo**: las rentas y los cobros fijos guardan de qué fueron (`Why` en `play.rs`, un byte antes reservado de los movimientos; `Shelf.pay`) y el historial lo dice.
- **Fichas** (`Looks.swift`, `Piece`): cada quien elige la suya junto a su nombre, sin repetir (si ya es de otro, se cambian), y sale en su tarjeta, también en los otros iPhones. Son 12: las 8 de la edición actual y 4 clásicas. Las siluetas son dibujos propios (`Piece*.imageset`, centradas; sin círculo, lo pidió: blancas en modo oscuro y negras en modo claro), que el usuario fue corrigiendo; el conjunto recuerda al juego de Hasbro: preguntarle antes de publicar en la App Store, como con los nombres.
- **Interés de hipoteca**: en un trato entre jugadores, quien recibe una hipotecada le paga al banco el 10% (`Tabletop.interests`), en la misma jugada. No se cobra en una bancarrota ni en un movimiento anotado a mano.
- Subasta: la abre y la cierra quien lleva la partida, sin reloj; oferta también por quien no tiene iPhone. Quien gana paga acercando su iPhone. No se guarda: si se cierra la app, se abre otra vez.

## Recursos

- Toda partida nueva lleva lo construido (`village.rs`): cada quien empieza con 2 poblados y 2 caminos. Costos, piezas y puntos son los del juego clásico; a los 10 puntos la app avisa quién ganó.
- **La app no reemplaza el juego**; lo pidió el usuario. El tablero, los dados y las piezas son los físicos: la app solo lleva las cartas de recursos, los cambios y las compras. Se quitaron, sin desplegar, los dados y los terrenos de cada poblado: no volver a proponerlos.
- **Dar**: lo que salió en los dados lo da el banco, desde el iPhone que lleva la partida, acercándolo al del jugador, que lo recibe sin aceptar; lo pidió el usuario. Los demás no tienen cómo tomar recursos. Vale para todo lo que el banco da sin pedir nada (`Tabletop.weigh`).
- **Orden de la página** (`VillageSections`), lo eligió el usuario: "Dar" solo y arriba (nada más en el iPhone que lleva la partida), Intercambiar y Banco juntos, "Construir" como lista con su costo (tenue lo que falta), y al final Ladrón y Cartas y puntos. Las filas son `IconRow`, como las del banco de Dinero. Lo que no se puede hacer no es un botón: iOS podría aclarar la fila entera, y lo que sí se tiene parecería faltar. El costo repite el icono (lo eligió el usuario).
- **Con el banco, acercando los iPhones**: comprar (`Job.build`), con un toque desde la partida, y cambiar (4, 3 o 2 por 1). Lo que da puntos sin comprarse y usar una carta están en "Cartas y puntos" (`PointsView`).
- **Los tratos se hacen tocando** (`ResourceTable`, `ResourceTile`), lo eligió el usuario tras comparar varios dibujos: un renglón por recurso, a todo lo alto; lo que das a la izquierda y lo que recibes a la derecha (Dar y devolver cartas, una sola columna). Tocar el recuadro suma uno; el − sale a la izquierda y el icono se corre a la derecha para quedar balanceado. Sin nombres: "3" es lo que tienes y "2/3" lo que das, a la derecha del icono (lo pidió: sobra ancho, no alto) y en diagonal, lo eligió entre tres dibujos. Lo que no se puede va tenue, sin aviso. En horizontal, cada lado es una fila, con el número abajo del icono. La barra de abajo (`DealBar` con `fixed`) siempre ocupa su lugar, para que nada se mueva, y dice el trato completo.
- **Ladrón** (`RobberView`), lo eligió el usuario con un dibujo: una sola página. Primero, qué pasó (salió un 7, o se usó un caballero, en recuadros que dicen qué hace cada uno); luego, los pasos numerados: devolver cartas (se ve quién falta), mover la pieza en el tablero y tocar a quién se le quita. Se roba acercando el iPhone al de la víctima (`Job.steal`): una carta al azar, sin preguntar; el historial no dice cuál. "Nadie", o quien no tiene iPhone, se confirma con ✓. La página se abre sola en los iPhones de quien debe devolver cartas (`Tabletop.owing`); la ✕ solo la cierra, y se vuelve desde la partida. Cancelarlo es solo de quien lleva la partida. La app no sabe quién está junto al ladrón: eso lo cuidan los jugadores.
- **Cartas secretas**: a cada iPhone se le mandan solo sus recursos y cuántas cartas tienen los demás (`SharedGame.cards`). El que lleva la partida ve los de quien no tiene iPhone.
- El camino más largo, el ejército y las cartas de punto se marcan a mano.
- **Movimiento anotado a mano** (`TransferForm`, en "Más", también en Dinero): de quién, a quién y qué, tocando; los títulos dicen "Ana → Banco". Elegir de un lado a quien está en el otro los cambia de lugar. De quien tiene su iPhone no se dicen las cartas.
- El ladrón a medias (`Robber`), como la subasta, no se guarda.

## Detective

- **Uno configura y los demás la reciben**, lo pidió el usuario: con "Unirse a una partida" acercan su iPhone, eligen su nombre y solo marcan sus cartas. Se pasan los nombres, el orden, los colores y las cartas que sobran (`Setup`, que cada quien ve desde su asiento), nunca las cartas ni la hoja. Luego cada partida es independiente (`Tabletop.copy`): la copia no se vuelve a compartir, y cada quien la termina en el suyo.
- Método de números: cada jugador tiene los suyos (1, 2, 3...) en su columna, uno por cada carta que mostró sin que la vieras. Con ✕ o ✓, los números quedan en chico abajo a la izquierda (lo eligió el usuario): la ✓ conserva los suyos; las demás, solo los que siguen sin resolver. Reglas de `cards.rs`: dos tachadas dan la tercera; cartas repartidas por mano; y si sus números sin cartas en común ya llenan lo que le falta, lo demás se tacha.
- Sin columna para el usuario, lo pidió: sus cartas llevan una línea en toda la fila y un ícono de persona, y las que ya se sabe de quién son, solo el nombre tachado. Lo que dedujo la app se ve más claro que lo marcado a mano, menos la ✓ de "?". Cuando en un grupo solo queda una posible, la ✓ se pone sola en la columna "?" y sale abajo, en "Solución".
- **Como la hoja de papel**, lo pidió: una sola cuadrícula con líneas (`RuledRow`), el nombre a la izquierda y las casillas pegadas, también en vertical; cada grupo empieza con una franja gris con su nombre en mayúsculas, para que no se confunda con el de una carta. Sin espacio en blanco de más: la columna de los nombres mide lo que el más largo, y las casillas se reparten el resto, con 44 puntos al menos. Con 6 jugadores en vertical los nombres no caben enteros: van en dos renglones o más chicos, nunca cortados. Lista del Duo doblado: unos 355 puntos de ancho.
- **Iniciales** en las columnas (`initials`: hasta 3 letras si se repiten); dejar presionada una dice el nombre. **Color de cada jugador**: se elige junto a su nombre al crear la partida, los 6 de los sospechosos, sin repetir, y pinta tenue su columna.
- **La hoja no se mueve al tocarla**, lo pidió: nada aparece ni desaparece encima de las filas. La ayuda, "Algo no cuadra" y la solución van en una barra fija abajo (`SheetBar`).
- Tocar una casilla: ✕, ✓, vacía, en ese orden: "no tiene" es lo que más se anota (medido: de 1.6 a 11 veces más, según los jugadores). Lo eligió el usuario, sin switch de modo. Lo que la app dedujo no se toca; se corrige con Deshacer. Tocar varias veces seguidas la misma casilla es una sola jugada.
- Al crear la partida solo se pueden marcar tantas cartas como tocan por jugador (18 entre los jugadores; con 4 o 5, hasta una más).
- **Rumor** (la sugerencia): el botón del globo con "?" (arriba a la derecha; en el Duo, en la columna) abre `RumorForm`, lo pidió el usuario: quién pregunta (ya elegido, el siguiente en turno: `Store.nextAsker`), sospechoso, arma, lugar, quién mostró y, si el usuario la vio, cuál. Todo a la vista, un toque cada cosa. No se guarda hasta decir quién mostró: "Nadie" también se elige. En la hoja ya no se tocan los nombres.
- **Recuadros de cartas** (`ChoiceTile`), al marcar tu mano y en el rumor: los sospechosos con una línea de su color; las armas con siluetas propias (`Weapon*.imageset`) que recuerdan a las oficiales sin copiarlas (el candelero, sin vela; la llave, ajustable y con detalles; las eligió el usuario): preguntarle antes de publicar, como con las fichas; los cuartos con símbolos de Apple. En la hoja no: los nombres ya van justos.
- Bajo el nombre de cada jugador, cuántas de sus cartas se conocen ("2/6"; "2/4–5" si no se sabe quién tiene una más). En tus cartas, un ojo en la columna de a quién ya se la enseñaste. Los pidió el usuario, del juego oficial, que trae también dudas (? y !): no se agregaron.
- **Cartas que sobran** (2 con 4 jugadores, 3 con 5; con 3 y 6, ninguna): se elige al crear la partida y se recuerda (`Spare`).
  - "En los cuartos", la regla del usuario y lo que sale primero: solo las ve quien entra. Todos tienen las mismas cartas y la hoja lleva una columna más, "Mesa" (`Holder.table`, 254 en las jugadas; `board` en `games.igr`), con un símbolo de mesa y su conteo. Ahí se marca la que se vio, y la app ya no la da por solución.
  - "Repartidas": se pregunta quién tiene una carta más (`extra`); se puede dejar sin contestar.

## Terminar

- Solo quien lleva la partida la termina, y elige quién ganó (`winner` en `games.igr`).
- Bancarrota: vende las casas a mitad de precio y le da todo a quien le debe o al banco. Cuando queda uno, la app avisa que ganó.

## Stack

- **Rust** para los datos y la lógica (`core/` y `ffi/`); **SwiftUI** para la interfaz; **UniFFI** como puente.
- **Almacenamiento**: el de Tally, archivos binarios de slots de 32 bytes, sin dependencias. Los textos van en `texts.igr`, de largo variable.
- **Compilar para iOS**: GitHub Actions con la imagen `xcode-27`, solo a mano. Si falla a los 15 minutos sin ejecutar ningún paso ("not acquired by Runner"), es GitHub sin Macs libres: relanzar la misma corrida, con permiso del usuario, conserva el número de build.
- Bundle ID `io.github.4phr0d1t3.igra`, Team `3F58P9B34B`.
- **Idiomas**: los 9 de Tally. Cada texto nuevo se agrega en todos.

## Estructura

- `core/`: datos y lógica. Sin UI y sin dependencias en tiempo de ejecución. Cada módulo documenta sus bytes.
  - `store.rs`, `table.rs`, `texts.rs`, `backup.rs`: los de Surca, con otras marcas.
  - `game.rs`: partidas (`games.igr`, `IGRG`) y jugadores (`players.igr`, `IGRP`), con su ficha o color (`look`, 0 si no tiene, como en las partidas de antes). El asiento 0 es el usuario; los demás, en orden de turno.
  - `play.rs`: jugadas, un `plays-<partida>.igr` por partida (`IGRL`). `joined` une las que se hacen juntas (los dos lados de un intercambio).
  - `purse.rs`: lo que tiene cada jugador.
  - `village.rs`: lo construido con recursos y sus puntos.
  - `estate.rs`: el tablero clásico, de quién es cada propiedad y sus reglas. `place.rs`: los nombres que les pone el usuario (`places.igr`, `IGRB`).
  - `cards.rs`: la hoja de detective y sus deducciones (el método de números). Una prueba reparte 300 partidas al azar y revisa que nunca deduzca algo falso.
  - `settings.rs`: color de la app (`settings.igr`, `IGRC`).
- `ffi/`: lo que ve Swift: `Shelf`. No tiene reloj: Swift dice la hora. `shelf.rs` (partidas), `plays.rs` (listar y deshacer), `purses.rs` (dinero, recursos y tratos), `board.rs` (tablero y bancarrota), `villages.rs` (construir y robar), `detective.rs`, `backup.rs`, `preferences.rs`. `tests/session.rs`: partidas completas.
- `ios/Sources/`: `Store` (envuelve a `Shelf`), `Tabletop` y `Wire` (los iPhones conectados), `Root` (pestañas y riel del Duo, los de Surca), `GameView` (partida actual, propia o de otro iPhone), `DealView` (cobrar, pagar, intercambiar, y unirse), `Places` (propiedades, cárcel y subasta), `Villages` (dar, construir, ladrón, ganador y bancarrota), `CardsView` (la hoja y el formulario del rumor), `Forms` (partida nueva, movimiento, nota), `Looks` (fichas, colores e iniciales), `Tiles` (los recuadros para elegir), `HistoryView`, `Names` (textos y símbolos de los números de Rust), y `SettingsView`, `TipsView`, `DataView` y `Look`, los de Surca.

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
2. (Falta probar) Pantallas.
3. ✅ Ícono, en capas (falta verlo en el iPhone).
4. (Falta probar) Pasar dinero entre iPhones, y el tablero clásico.
5. Publicar: textos en 9 idiomas, propinas y capturas.

Ideas: nombres de cartas editables (cada edición cambia), más tipos de juego (marcador de puntos).
