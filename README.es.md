# reminders-use

[English](README.md) · [中文](README.zh-CN.md) · [日本語](README.ja.md) · Español

Recordatorios de Apple desde la terminal, para ti y para agentes de IA. Forma parte de la [familia *-use](https://github.com/leeguooooo/plugins).

```bash
reminders-use add "Reply to Kim: book the venue" --due 2026-03-13 --key mail:42
reminders-use today
reminders-use done r7kmbktw
reminders-use rm r7kmbktw                   # recuperable durante 30 días
reminders-use changes --since 12 --json     # lo que has completado, cambiado o eliminado
reminders-use --help
```

## Instalación

```sh
curl -fsSL https://raw.githubusercontent.com/leeguooooo/reminders-use/main/install.sh | sh
reminders-use authorize
```

Requiere macOS 14 o posterior. El sistema pregunta una sola vez, en nombre de reminders-use, y la respuesta vale para quien lo llame: una terminal, una tarea de launchd u otra app. Las actualizaciones la conservan. Sin acceso total al disco, sin contraseña de administrador y sin API privadas.

## Qué toca

- **Solo las listas que ha creado.** Para darle acceso a una tuya, ejecuta `reminders-use lists open NOMBRE`: la app te pregunta en su propia ventana. `lists close NOMBRE` lo retira. De las demás listas no revela ni el nombre.
- **No lo que tú has decidido.** Con la misma `--key`, `add` actualiza el recordatorio que escribió antes. Si lo has cambiado, completado o eliminado, se queda como lo dejaste.
- **`rm` guarda una copia 30 días** en este Mac. La copia no incluye avisos por ubicación, etiquetas, subtareas, secciones ni adjuntos: la API pública de Apple no los ofrece.
- **`changes` avisa de una eliminación un minuto después**, o diez si falta la lista entera, porque quizá solo se esté sincronizando.

## Privacidad

Los recordatorios se sincronizan por iCloud con tus otros dispositivos y pueden verse en la pantalla bloqueada. Se rechazan los títulos y notas que parecen contener un código, una contraseña o una clave. Es un filtro, no una garantía.

El permiso pertenece a reminders-use, así que cualquier programa que se ejecute con tu usuario puede usarlo, dentro de las listas indicadas. No protege contra software malicioso en tu Mac.

El registro de lo escrito está en `~/Library/Group Containers/6ZPXG4KVVS.com.leeguooooo.reminders-use/`. Desde macOS 15, el sistema te pregunta antes de que otro programa entre en esa carpeta. Un programa con acceso total al disco no tiene ese límite: puede leer el registro y modificarlo para darse acceso a otras listas tuyas. No se envía nada; solo `upgrade` se conecta a GitHub.

## Para programas

Todas las órdenes admiten `--json`. `add` responde `created`, `updated`, `unchanged` o `kept` con el motivo. Con `--if-untouched`, `edit`, `done`, `undo` y `rm` omiten lo que el usuario ha cambiado. Códigos de salida: 1 sistema, 2 orden o fecha incorrecta, 3 sin permiso, 4 no encontrado, 5 rechazado.

La orden pasa la petición, por un socket que solo tu usuario puede abrir, a una pequeña app sin ventana. macOS la inicia cuando hace falta y se cierra tras un minuto sin trabajo.

## Desinstalación

```sh
reminders-use quit
rm -rf ~/.local/bin/reminders-use ~/Library/Application\ Support/reminders-use
```

Tus recordatorios se conservan.

## Trabajo previo

La idea de una app propia que tiene el permiso viene de [RemCTL](https://github.com/viticci/remctl), que hace mucho más y necesita acceso total al disco. Véanse también [rem](https://github.com/BRO3886/rem) y [remindctl](https://github.com/openclaw/remindctl). No se ha usado código suyo.

MIT
