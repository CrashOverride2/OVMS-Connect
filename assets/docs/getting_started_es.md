# De la caja a la app

Esta guía recorre el camino completo una sola vez: módulo OVMS nuevo,
teléfono, conexión funcionando. Calcula unos diez minutos. No necesitas
conocimientos previos ni ordenador: lo que de otro modo habría que copiar a
mano lo genera y lo escribe la propia app.

> **¿Cuál es mi camino?** Con una cuenta en el servidor PyOVMS Turboserv
> (`turboserv.0-c.de`), ya creada o por crear, los cinco pasos de abajo son
> todo el camino. Si tienes tu propio broker MQTT o un servidor OVMS V2, la app
> se conecta a él bajo *Otro servidor* y el módulo se configura desde su propia
> interfaz web — ver *Si prefieres hacerlo a mano* al final.

## Qué necesitas

- Un módulo OVMS en estado de fábrica (V3.3 o Lilygo)
- Tu teléfono con esta app
- El nombre y la contraseña de un WiFi doméstico que llegue hasta donde aparcas
  — o una tarjeta SIM, si tu módulo tiene módem

## 1. Crear una cuenta

[[anchor:register]]

Crea una cuenta en Turboserv y confirma el correo. Aquí eliges la **contraseña
de la cuenta**, tu acceso al servidor en esta app y en el navegador.

[[action:register]]

> **Haz esto en tu red habitual.** Registrarse necesita internet. Del WiFi del
> módulo se ocupa la app más adelante — y solo ella lo usa, así que tu
> teléfono conserva su conexión.

## 2. Iniciar sesión en la app

[[anchor:login]]

Inicia sesión con la misma cuenta. La app obtiene así su propio acceso: no hay
ninguna clave que copiar ni nada que teclear dos veces.

[[action:login]]

Si la cuenta aún no tiene ningún vehículo, la app te lleva directamente a la
configuración del módulo. Instálalo antes, como se describe en el paso 3.

## 3. Instalar el módulo

Si tu módulo tiene datos móviles, inserta primero la tarjeta SIM. Después
conecta el módulo al puerto OBD. Casi siempre está en el hueco de los pies del
conductor, bajo el volante.

El módulo arranca solo y abre su propia red WiFi al cabo de un minuto
aproximadamente.

## 4. Configurar el módulo

[[anchor:setup]]

A partir de aquí toma el mando el asistente. Tú pones un nombre al vehículo y
él lo registra en el servidor.

[[action:setup]]

Después la app se conecta al WiFi del módulo — tú solo confirmas la pregunta
que te hace el teléfono. Si eso falla, el asistente muestra las credenciales y
te conectas a mano: red `OVMS`, contraseña `OVMSinit`. Son los valores de
fábrica del firmware.

Luego el asistente pide cuatro cosas:

- **El vehículo.** La lista de tipos de vehículo viene del propio módulo y
  depende de su firmware. Busca por nombre o código. Si falta tu coche, elige
  *No está en la lista*. El asistente toma las unidades y la zona horaria de la
  app y del teléfono.
- **Cómo se conecta el módulo.** Tarjeta SIM, WiFi doméstico o ambos. Puedes
  buscar tu WiFi doméstico. Para la SIM necesitas el **APN** de tu operador; si
  lo dejas vacío se escribe "internet", que sirve para la mayoría de tarjetas
  normales. Una SIM IoT o de empresa suele tener el suyo.
- **La contraseña del módulo.** Ya está rellenada. Guárdala y marca *He
  guardado esta contraseña*.
- **El PIN del vehículo.** Al menos cuatro dígitos que eliges tú. El módulo lo
  pide para bloquear y desbloquear el coche y para el modo valet.

Con *Configurar módulo* el asistente lo escribe todo en el módulo y muestra el
progreso. Después el módulo se reinicia y se conecta por tu WiFi doméstico o
por la SIM.

> Desde el reinicio, el WiFi del módulo se llama como el identificador de tu
> vehículo y usa la contraseña del módulo. La app rellena ambas cosas por ti,
> para que más adelante puedas conectarte al coche directamente aunque no haya
> red.

## 5. ¿Ha funcionado?

Cuenta con uno o dos minutos tras el reinicio hasta que el coche informe. En
tres sitios ves hasta dónde ha llegado:

1. **En la app**: el vehículo aparece y muestra un nivel de carga. Entonces
   está todo listo.
2. **En la interfaz web del servidor** (`turboserv.0-c.de`): el vehículo figura
   como `Online (V3)`. Si pone `Offline`, el módulo no llega al servidor —
   normalmente es por el WiFi.
3. **En el propio módulo** (`http://192.168.4.1`, usuario `admin`): si está
   conectado a internet pero el servidor no lo ve, las credenciales suelen ser
   incorrectas.

## Si algo falla

- **El asistente no encuentra el módulo.** Normalmente aún está arrancando —
  dale un minuto e inténtalo de nuevo. Si ya se configuró antes, su red ya no
  se llama `OVMS`: abre *¿El módulo ya estaba configurado? Introduce su red* e
  indica su red y su contraseña actuales.
- **El módulo pide su contraseña durante la configuración.** Entonces ya se
  configuró antes. Introduce la contraseña actual del módulo o elige
  *Restablecer valores de fábrica*. Eso borra toda su configuración y es la
  mejor opción para un módulo de segunda mano.
- **El teléfono pide el permiso de red local.** Concédelo — sin él el sistema
  descarta las peticiones de la app en silencio y el módulo parece muerto. Si
  lo rechazaste, puedes concederlo después: en Android en *Ajustes →
  Aplicaciones → OVMS Connect → Permisos*, en iOS en *Ajustes → Privacidad y
  seguridad → Red local*.
- **No aparece el WiFi del módulo.** Espera un minuto aproximadamente. Algunos
  coches cortan la alimentación del puerto OBD tras un rato parados — abre una
  puerta o da el contacto un momento.
- **El vehículo sigue desconectado.** Comprueba si tu WiFi llega de verdad
  hasta donde está el coche. Es la causa más frecuente.
- **Cambiar el WiFi o la SIM más adelante.** Se hace en *Más → Configuración
  del módulo*, en las páginas *WiFi* y *Red móvil*.

## Las contraseñas de un vistazo

Aparecen varias contraseñas a la vez y es fácil confundirlas:

- **Contraseña de la cuenta** — tu acceso al servidor, en esta app y en el
  navegador. La eliges al registrarte.
- **Contraseña del módulo** — protege la interfaz web del módulo. La app
  propone una y la escribe; **esta es la que tienes que guardar.**
- **PIN del vehículo** — el módulo lo pide para bloquear y desbloquear el coche
  y para el modo valet. La app lo pregunta cada vez y no lo guarda;
  **recuérdalo.**
- **Contraseña del WiFi doméstico** — ya la conoces.
- **Contraseña de servidor del módulo** — la app la genera y la introduce en
  ambos lados. No la necesitas.

> Un módulo nuevo **no** tiene contraseña de módulo. Hasta que se fija una,
> cualquiera al alcance de la radio puede abrir su interfaz web — y controlar
> el coche a través de ella. Por eso el asistente fija una.

## Si prefieres hacerlo a mano

El módulo trae su propio asistente de configuración (`http://192.168.4.1`,
usuario `admin`, contraseña vacía al principio). Cubre la contraseña del
módulo, el WiFi y la actualización del firmware.

Dos cosas importan ahí:

- Su paso 4 configura el **Servidor V2**. El camino descrito aquí va por el
  **Servidor V3 (MQTT)**, que tienes que añadir después en
  *Config → Server V3 (MQTT)* — sin él la app se queda vacía. La app también
  puede hablar directamente con un servidor V2. Es un tipo de servidor propio:
  se elige en *Config → Conexión al servidor → Otro servidor* y no necesita
  ninguno de los pasos anteriores.
- Desactiva el gestor de contraseñas al entrar en el módulo. Algunos
  navegadores rellenan el ID del vehículo como usuario; el correcto es
  `admin`.

Los valores para Turboserv los genera el asistente *Añadir vehículo* en
`turboserv.0-c.de`.
