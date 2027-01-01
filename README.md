# PocketBank

[English](README.en.md)

Addon para **WoW Forever** (Interface 16001) que muestra el banco, las bolsas, el equipo y el correo de tu personaje, y también los de los demás personajes de tu cuenta, sin tener que visitar el banco. Alternativa moderna a BankItems, que ya no tiene soporte.

> **Estado:** versión 0.11.0. Las novedades llegan en actualizaciones pequeñas y periódicas.

![Banco de un personaje](docs/img/capturas/PocketBank-0.10.0-banco.png)

![Cuántos tiene cada personaje de un objeto](docs/img/capturas/PocketBank-0.10.0-recuento.png)

![Correo de un personaje, con su caducidad](docs/img/capturas/PocketBank-0.10.0-correo-tooltip.png)

![Equipo de un personaje](docs/img/capturas/PocketBank-0.10.0-equipo.png)

![Buscador de toda la cuenta](docs/img/capturas/PocketBank-0.10.0-buscar.png)

![Lista de la compra](docs/img/capturas/PocketBank-0.11.0-compra-productos.png)

![Descanso de todos los personajes](docs/img/capturas/PocketBank-0.11.0-descanso.png)

## Requisitos

- WoW Forever (cliente `_forever_`, Interface 16001).

## Instalación

Desde la aplicación de CurseForge (elige tu instalación de Forever) o en https://www.curseforge.com/wow/addons/pocketbank. A mano: copia la carpeta `PocketBank` en `World of Warcraft\_forever_\Interface\AddOns\` y reinicia el juego.

## Uso

1. Con cada personaje, visita una vez el banco y un buzón: PocketBank guarda lo que hay, y lo vuelve a guardar cada vez que los abres. Las bolsas y el equipo se guardan solos (el llavero no).
2. Haz clic en el botón del minimapa para abrir o cerrar la ventana, estés donde estés. `Esc` también la cierra.
3. Elige un personaje en el desplegable de arriba y usa las pestañas de la derecha: banco, bolsas, equipo y correo.
4. En el correo, los objetos a los que les quedan tres días o menos llevan los días encima. Al pasar el ratón se ve quién lo manda y cuándo caduca, y debajo está el dinero que espera. Lo que llega contra reembolso no se incluye.
5. Al entrar al juego, una línea en el chat avisa si el correo de alguno de tus personajes caduca en tres días o menos. También se ve al pasar el ratón por el botón del minimapa.
6. En cualquier parte del juego (bolsas, chat, vendedores, subasta…), el tooltip de un objeto indica cuántos tiene cada personaje y dónde, y el total si lo tienen varios. Mayús + clic en la ventana lo enlaza en el chat.
7. Para encontrar un objeto, escribe parte de su nombre en la caja de búsqueda: salen los que coinciden en toda la cuenta, uno por objeto con el total (hasta 80).

### Lista de la compra

1. Abre la pestaña **Compra** (la de abajo), escribe un nombre o elige una profesión, di cuántas y para quién, y pulsa **Añadir a la lista**. También puedes hacerlo con el botón **A la compra** de la ventana de profesiones.
2. **Por producto** enseña cada cosa apuntada y sus materiales; **Ir a la subasta** y **Vendedor**, lo que queda por comprar en cada sitio.
3. En la casa de subastas, la lista sale al lado: **Buscar** busca ese objeto. Lo comprado se tacha solo.
4. En el buzón, **Preparar envío** pone el destinatario y adjunta lo justo. Revisa la carta y envíala.

La lista que sale en la subasta y el buzón se puede quitar en las opciones.

### Descanso

La pestaña **Descanso de tus personajes** los ordena por experiencia descansada. Haz clic en uno para ver sus bolsas. La de los que no están conectados se calcula con el tiempo que ha pasado.

El modelo 3D del equipo sale en el personaje conectado y en los de su misma raza y sexo; con otras razas el juego no permite cargarlo.

La ventana y el botón del minimapa se pueden arrastrar y recuerdan su posición.

### Opciones

Haz clic en la rueda de la ventana, clic derecho en el botón del minimapa o abre Esc → Opciones → AddOns → PocketBank. Ahí puedes devolver la ventana a su sitio, ocultar el botón del minimapa, quitar los recuentos del tooltip y los avisos, y borrar los datos de un personaje que ya no uses.

Una flecha dorada en el botón del minimapa avisa de que hay una versión más nueva. Los addons no pueden conectarse a internet: PocketBank se entera por los jugadores de tu hermandad o de tu grupo que ya la tienen. Solo envía su nombre y su versión.

Para diagnóstico quedan `/pb debug`, `/pb frames` y `/pb paperdoll`, que se guardan al hacer `/reload`.

## Desarrollo

Se trabaja con una junction `AddOns\PocketBankDev` que apunta a esta carpeta, con su propio `PocketBankDev.toc` (ignorado por git). Solo una de las dos copias (publicada o dev) debe estar activa a la vez. Montarla o desmontarla exige el juego cerrado. El plan de trabajo y la cola de entregas están en `.agents/plans/` (no se sube a GitHub).

## Créditos y licencia

**PocketBank** está desarrollado y mantenido por **WarCrafted**.
Copyright (C) 2026 WarCrafted.

Licencia [WNCL-1.0](LICENSE): puedes usarlo, estudiarlo, modificarlo y compartirlo gratis con fines no comerciales. Venderlo o cualquier uso comercial requiere permiso por escrito.

Las copias y los forks deben conservar esta atribución y enlazar a https://github.com/warcrafted-server/pocketbank.

### Material de terceros

Este proyecto no contiene material de terceros.

Web: https://campfire.techmarc.es/pocketbank
