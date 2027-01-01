# Changelog

Todos los cambios relevantes de este proyecto se documentan aquí.
El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el proyecto usa [SemVer](https://semver.org/lang/es/).

## [Sin publicar]

## [0.11.0] - 2027-01-01

### Añadido

- **Lista de la compra:** una pestaña nueva para apuntar objetos o recetas, y cuántos, para ti o para otro de tus personajes. Dice qué materiales hacen falta, cuántos tenéis ya entre todos y qué queda por comprar, en la subasta o al vendedor.
- En la casa de subastas, la lista sale al lado con un botón para buscar cada cosa, y lo que compras se va tachando solo.
- En el buzón, **Preparar envío** pone el destinatario y adjunta la cantidad justa para el personaje que la necesita. El envío lo haces tú.
- Botón **A la compra** en la ventana de profesiones.
- **Descanso de cada personaje:** una pestaña con la experiencia descansada de todos y cuándo llegarán al máximo. La de los que no están conectados es una estimación.

### Cambiado

- En el recuadro de un objeto, quién lo tiene y cuántos va en un bloque aparte, al final, sin partir en dos los precios.

### Corregido

- Pasar el ratón por tu propio equipo en la ventana ya no apaga la comparación de objetos del resto del juego.

## [0.10.0] - 2026-12-28

### Añadido

- **El correo de cada personaje:** una pestaña nueva con los objetos y el dinero que esperan en cada buzón, quién los manda y cuándo caducan. Visita un buzón una vez para guardarlo. El contra reembolso no se incluye: todavía no es tuyo.
- **Aviso de caducidad:** una línea en el chat al entrar al juego, y en el tooltip del botón del minimapa, si el correo de alguno de tus personajes caduca en tres días o menos. Se puede quitar en las opciones.
- El tooltip de los objetos y el buscador de la cuenta también cuentan el correo.
- **Borrar un personaje** que ya no uses, desde las opciones.
- Una rueda en la ventana abre las opciones. Desde ahí se abre la ventana, se devuelve a su sitio y se ve lo que viene.

### Cambiado

- Si usas Uniframe, mostrar u ocultar el botón del minimapa es ahora la misma opción en los dos addons.

### Corregido

- El retrato de tu personaje en la ventana ya no se estropea al cambiar de pestaña.

## [0.9.0] - 2026-12-27

### Añadido

- Aviso de versión nueva: una flecha dorada en el botón del minimapa, y la versión en su recuadro, cuando otro jugador de tu hermandad o de tu grupo tiene una más nueva. Solo se envían el nombre y la versión del addon, nunca en combate ni en mazmorras, y se puede quitar en las opciones.

### Cambiado

- En la lista de addons del juego, todos los de Campfire Addons salen juntos, y al pasar el ratón por encima se ve la dirección de la web.
- Icono propio, una bolsa con una moneda, en el minimapa y en la ventana.

### Corregido

- El addon enseña su icono en la lista de addons del juego, en vez de un interrogante.

## [0.8.0] - 2026-11-30

### Añadido

- Panel de opciones del juego, con `/pb options` o clic derecho en el botón del minimapa: mostrar u ocultar el botón del minimapa y los recuentos en el tooltip de los objetos.

## [0.7.0] - 2026-11-25

### Añadido

- Buscador en la ventana: busca por nombre en el banco, las bolsas y el equipo de todos los personajes de la cuenta. Muestra una casilla por objeto con el total (hasta 80); el reparto por personaje lo da el tooltip.

### Corregido

- El fondo de la ventana llega hasta el borde inferior, sin una franja aparte para el dinero.

## [0.6.0] - 2026-11-21

### Añadido

- La ventana se puede mover arrastrándola por el título o el fondo; recuerda su posición (esquina superior izquierda, la misma para toda la cuenta) y no se sale de la pantalla.
- `/pb reset` devuelve la ventana a su sitio por defecto.

## [0.5.0] - 2026-11-20

### Añadido

- Tooltip de los objetos con cuántos tiene cada personaje de la cuenta (nombre en el color de su clase y el reparto entre banco, bolsas y equipo), y el total cuando lo tienen varios. Funciona en cualquier tooltip de objeto del juego (bolsas, chat, vendedores, subasta…), no solo en la ventana de PocketBank.

## [0.4.0] - 2026-11-18

### Añadido

- Equipo: se guarda solo al entrar al juego y al cambiarlo. Tercera pestaña lateral con una copia de la hoja de personaje (casillas, fondo de su raza, nivel y clase), también para los demás personajes. Modelo 3D: el personaje conectado tal cual; otro de la misma raza y sexo, con el cuerpo del conectado y su equipo guardado; de otra raza, sin modelo y con un aviso, porque el juego no permite cargarlo. Las armas se ven envainadas, como en la hoja del juego.
- Tooltip de cada pieza de equipo sin la comparación con lo que llevas puesto.
- Diagnóstico `/pb paperdoll`.

## [0.3.0] - 2026-11-18

### Añadido

- Bolsas: se guardan solas al entrar al juego y en cada cambio (mochila, las cuatro bolsas y la casilla de la bolsa de profesión; el llavero no). Pestaña lateral nueva que las muestra en la misma rejilla, también las de los demás personajes, con su propio aviso si aún no hay datos.

## [0.2.0] - 2026-11-17

### Añadido

- Selector de personaje en la ventana: desplegable con todos los personajes guardados (nombre completo en el color de su clase, el conectado primero) que muestra el banco, el dinero y la fecha de la última visita del elegido, con el icono de su clase como retrato. Recuerda el elegido al cerrar y abrir la ventana.
- Aviso propio para los personajes que aún no han visitado el banco.

### Corregido

- El dinero guardado podía quedar a 0 al cerrar sesión; ya no se sobrescribe al salir y se guarda también al entrar en el mundo.
- El aviso de «sin datos» quedaba tapado por las casillas; ahora se ve encima, sobre una franja oscura.

## [0.1.0] - 2026-11-17

### Añadido

- Escaneo del banco al visitarlo: guarda el contenido del banco y de sus bolsas por personaje (clave GUID, porque Forever no tiene reinos), con la fecha, el dinero, la clase, el nivel y el nombre de dos partes.
- Ventana del banco de solo lectura con el aspecto del banco del juego: marco con retrato, rejilla de 8 columnas con las bolsas del banco como filas extra, pestaña lateral, fecha del último escaneo y dinero.
- Tooltip de cada objeto; Mayús + clic enlaza el objeto en el chat.
- Botón del minimapa (arrastrable, recuerda su posición) y `/pb` para abrir o cerrar la ventana; `/pb version`.
- Diagnóstico `/pb debug` y `/pb frames` para soporte.
- Localización en español e inglés.
