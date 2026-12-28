## 2.4.3

### Novedades

- Configuración de PyOVMS: en un destinatario de correo se indica ahora si la dirección aún no está confirmada. El servidor envía primero a cada dirección nueva un correo con un enlace y manda las notificaciones cuando se confirma; allí también puedes volver a enviar el enlace. Requiere un servidor OVMS a partir de la versión 2.8.0.

### Corregido

- Comandos: los botones, el asistente de voz y los atajos solo indican éxito cuando el comando se ha enviado de verdad. Si el módulo rechaza un comando o no responde, por ejemplo al bloquear con un PIN incorrecto, la app ahora lo indica. El PIN también llega al módulo en los atajos de bloqueo, desbloqueo y modo valet.
- Varios vehículos: tras cambiar de vehículo, una página del módulo abierta, la programación del clima o un comando en espera podían llegar todavía al vehículo equivocado. Está corregido.
- Las advertencias de neumáticos y batería del nivel más alto no se mostraban como alarma.
- Conexión: más estable tras intentos de conexión cancelados y cambios rápidos de vehículo. Sin red, los últimos valores siguen visibles, las credenciales incorrectas se indican como tales y un servidor V2 que no responde ya no deja la app en «Conectando» para siempre.
- Configuración del módulo: un ajuste solo se considera guardado cuando el módulo confirma exactamente eso. Los acentos y caracteres especiales llegan sin cambios. Si el módulo se niega a mostrar sus ajustes, ya no aparecen los valores predeterminados.
- Actualización de firmware: si el móvil pierde la red poco antes del final, la actualización ya no se da por correcta.
- Widgets: la «última actualización» muestra la antigüedad de los datos del vehículo en lugar de «Ahora mismo». Conservan el vehículo y los ajustes al restaurar la pantalla de inicio.
- Widget pequeño: ahora se adapta a la altura de su espacio en la pantalla de inicio. En una sola fila de la cuadrícula, la temperatura y el cuentakilómetros siguen visibles en lugar de quedar cortados, y con más espacio el indicador crece.
- Los vehículos eliminados ya no dejan datos en los widgets, y este dispositivo deja de recibir notificaciones push de ellos.
- Deslizar entre pestañas: los deslizamientos rápidos y algo inclinados se reconocen de forma fiable, también sobre la imagen del vehículo.
- Editor de diseño: restablecer e importar ahora piden confirmación.
- Historial y viajes: las curvas elegidas se conservan tras un error de carga, las estadísticas son correctas también con el cambio de hora y los puntos sin coordenadas ya no deforman la ruta.
- Seguridad: la clave API permanece en tu servidor cuando una petición se redirige, y los PIN de la SIM y las claves en direcciones de mapas ya no aparecen en el registro.

## 2.4.2

### Novedades

- Deslizar entre pestañas: en el móvil, un deslizamiento hacia la izquierda o la derecha te lleva a la pestaña siguiente o anterior. El mapa y la imagen ampliada del vehículo se quedan con el deslizamiento; ahí cambias, como hasta ahora, con la barra inferior.

### Corregido

- Configuración del módulo: a través de la conexión con el servidor, páginas como «Red móvil» mostraban a veces todos los valores como predeterminados aunque el módulo había guardado los cambiados. El módulo rechaza una petición cuando está atendiendo demasiadas a la vez; ahora la app vuelve a preguntar en lugar de interpretar el rechazo como «nada guardado».

## 2.4.1

### Novedades

- Historial: se pueden superponer hasta cuatro curvas, cada una con su propio color – por ejemplo el estado de carga y la temperatura exterior. Las curvas con unidades distintas tienen cada una su propia escala, la primera a la izquierda y la segunda a la derecha; toca el gráfico para ver los valores exactos. Tu selección se guarda y forma parte de la copia de seguridad de la configuración.
- Historial: además de un día hasta un año, ahora hay «3 horas» y un periodo propio con el inicio y el final que elijas.
- Historial: las curvas son ahora suaves en lugar de escalonadas – un valor sigue valiendo hasta que llega uno nuevo, solo las transiciones están redondeadas. Pellizca con dos dedos para ampliar el periodo y desplazarte por él; un botón arriba a la derecha vuelve a mostrarlo todo. Si giras el móvil, el gráfico ocupa toda la pantalla.
- Ahora también puedes editar los botones del panel en Ajustes → Campos del panel → Botones: todo lo que afecta al panel, en un solo sitio. La búsqueda de ajustes los encuentra ahí. En Comandos del vehículo, el botón sigue abriendo el mismo editor.
- Cabecera más compacta: la barra de título y la línea de conexión debajo ocupan menos altura, y queda más espacio para el panel y las demás páginas. La línea de conexión tiene ahora siempre la misma altura, también mientras se conecta.
- Configuración del módulo: una red WiFi puede ser ahora abierta (sin contraseña) y tener su propia dirección MAC. Además, nuevo: «Preferir la red móvil con el vehículo encendido» y, con el firmware original actual, «En línea solo con conexión al servidor», los apagados de la gestión de energía ligados al WiFi y el ahorro de energía periódico para vehículos que pasan mucho tiempo parados.
- Configuración del módulo: páginas nuevas para el servidor V2 (para las apps OVMS clásicas), el servidor web del módulo, las notificaciones de Pushover con mensaje de prueba y la contraseña del módulo; cuando la app la cambia, usa la nueva de inmediato para la conexión directa y, si quieres, también para el punto de acceso. Con el firmware original actual, la hora y la zona horaria pueden venir de la red móvil.
- Editor de configuración: descripciones para la carga de mantenimiento de 12 V del smart EQ y los nuevos ajustes del servidor V2.

### Corregido

- Ajustes WiFi del módulo: las entradas adicionales de una red (IP fija, MAC propia) aparecían como redes propias y quedaban al borrar la red.
- Gestión de energía: «Apagar tras la alerta de 12 V» ya no se ofrece con el firmware original actual, donde ya nada lee este ajuste.
- Editor de configuración: ya no se ofrecen dos ajustes del Twingo que el módulo borra al arrancar; el valor por defecto del reinicio de red del smart EQ es ahora correcto (20 en vez de 30 minutos), y la descripción de la corrección de neumáticos del servidor V2 para una app antigua dice ahora lo que hace.

## 2.4.0

### Novedades

- Historial: en «Más», la app muestra el historial de los valores más importantes de tu vehículo – estado de carga, autonomía, salud de la batería, tensiones, temperaturas, cuentakilómetros y más – en periodos de un día a un año. Un hueco en la línea significa que el vehículo no estuvo localizable durante ese tiempo. Requiere un servidor OVMS que registre el historial; se activa para cada vehículo en Ajustes, en «Configuración de PyOVMS».
- Tarjeta de estado del vehículo renovada (Ajustes → Campos del panel → Estado del vehículo): sobre la barra de carga hay tres sitios fijos y debajo, líneas que creas tú – arrastra un valor a un sitio, a una línea o al + para una línea nueva. Los valores sobre la barra son de serie tan grandes como el estado de carga.
- El estado de carga es ahora un valor como cualquier otro: puedes moverlo, cambiar su tamaño, mostrarlo solo en ciertos estados o quitarlo. Lleva consigo el icono de estado de la tarjeta. Tu tarjeta actual lo conserva donde estaba.
- La barra de carga puede mostrar cualquier métrica, con su propio mínimo y máximo – toca la barra en el editor.

### Corregido

- El panel ya no salta: cuando un valor de la tarjeta de estado del vehículo aparecía o desaparecía – por ejemplo la pérdida de carga al cargar –, la línea se partía y todo lo de debajo se desplazaba. Cada valor tiene ahora un sitio fijo; uno sin valor lo deja libre, y un valor demasiado largo se reduce o se acorta en lugar de partirse.

## 2.3.11

### Novedades

- Opciones de desarrollador: el modo desarrollador graba un registro de diagnóstico que puedes ver y compartir en un informe de error.
- Configuración del módulo: velocidad del módem y vuelta al firmware anterior tras una actualización fallida (firmware actual).
- Actualización de firmware: si el módulo rechaza una imagen, la app indica el motivo.

### Corregido

- Conexión wifi directa: un valor no válido del módulo hacía desaparecer grupos enteros de datos, como la temperatura exterior e interior o las luces.
- La conexión wifi directa no recibía datos en vivo si el módulo tenía contraseña.

## 2.3.10

### Corregido

- A veces faltaba el símbolo del vehículo en el mapa – tanto en la pestaña del mapa como en el mapa que se abre desde un punto de carga, sobre todo con el vehículo aparcado. Ahora aparece de forma fiable, igual que los puntos de carga.
- Las entradas largas de los campos de selección ya no se salen del borde, por ejemplo al cambiar el modo wifi en la configuración del módulo o al elegir un servidor. Un texto demasiado largo se acorta ahora con «…».

## 2.3.9

### Nuevo

- Si tienes varios vehículos guardados, ahora cambias entre ellos desde cualquier parte: el nombre de la barra de título responde al deslizamiento en todas las pestañas que lo muestran – vehículo, mapa y más –, no solo en el panel.
- Una barra de título más ordenada: solo muestra la campana, el nombre del vehículo y como mucho un botón de la pestaña, y el nombre queda justo en el centro en todas las pestañas. Para cambiar de vehículo, desliza sobre el nombre. Para actualizar, tira de la página hacia abajo, ahora también en la pestaña del vehículo. La conexión WiFi directa es el símbolo WiFi de la línea de conexión, en todas las páginas.
- En el primer inicio, la aplicación ofrece un breve recorrido por sus cinco páginas. Si lo rechazas, las demás indicaciones también quedan desactivadas hasta que las vuelvas a activar en los ajustes.

### Corregido

- Todas las credenciales se guardan ahora en el almacén seguro del dispositivo: la contraseña del módulo, la clave de su punto de acceso, las contraseñas de los vehículos y las claves de API. Una copia de seguridad de la configuración ya no se las lleva consigo. Además, los accesos directos a comandos van firmados y ejecutan únicamente el comando para el que se crearon, y un enlace a un vehículo cambia solo a uno que ya tengas guardado.
- En torno al módulo: si rechaza el reinicio, la aplicación lo dice y vuelve a ofrecerlo. Una actualización ya no sobrescribe los valores que acabas de escribir. Y los ajustes de wifi te avisan enseguida si el nombre de red o la contraseña son demasiado largos.
- La conexión con el módulo aguanta mejor: una conexión cortada se cierra limpiamente, las reconexiones son más fiables y desaparecen las notificaciones duplicadas.
- Correcciones menores: un widget que sigue al vehículo seleccionado muestra los valores correctos justo después de un cambio. Un cambio del panel o del diseño que no se puede guardar ya no desaparece sin decir nada. Y si no se puede abrir un archivo de mapa sin conexión, aparece el mapa estándar en lugar de uno vacío.

## 2.3.8

### Corregido

- Tras cambiar de vehículo, la línea de estado a veces mostraba «Datos obsoletos» aunque el vehículo seleccionado estaba accesible con normalidad. Los datos en directo de otro vehículo ya no influyen en ella.
- En algunos dispositivos el mapa no encontraba tu propia posición: tras permitir el acceso a la ubicación, el indicador de carga giraba sin parar. El seguimiento de la ubicación y la navegación vuelven a funcionar.

## 2.3.7

### Novedades

- Con varios vehículos, desliza a la izquierda o a la derecha sobre el nombre del vehículo en la barra de título del panel para cambiar al siguiente o al anterior. Unos puntos bajo el nombre indican qué vehículo está seleccionado.

### Corregido

- Un toque en un widget de la pantalla de inicio abre la app sin reconstruir la vista, también cuando el vehículo ya se muestra. Las pestañas abiertas conservan su estado.

## 2.3.6

### Novedades

- Una barra muestra el progreso al cargar un archivo de registro del módulo.
- Al conectar con el WiFi del módulo, la línea de estado cuenta los segundos.
- El editor de configuración conoce el Renault Kangoo 3 E-Tech y más ajustes del Zoe Ph2.

### Corregido

- La conexión con el WiFi del módulo a veces se quedaba bloqueada hasta reiniciar la app.
- Los datos en directo aparecen antes tras conectar.
- La lista de vehículos y las notificaciones ya no se pierden, y cambiar rápido de vehículo ya no mezcla valores.
- Si se corta la conexión directa con el módulo, la app vuelve a conectar en lugar de mostrar valores antiguos.
- «Ignorar errores de certificado» se aplica ahora en toda la app.
- Menos consumo de batería.
- Configuración del módulo: los datos móviles siguen disponibles aunque el módulo no responda.
- Los accesos directos ya no reinician la app si ya está abierta.
- Si la app no puede iniciarse, muestra una página de error con «Reintentar» en lugar de quedarse colgada.

## 2.3.5

### Novedades

- **Widgets de la pantalla de inicio personalizables**: cada widget tiene ahora sus propios ajustes, que se eligen al colocarlo y se cambian después editando el widget. Elige qué tres valores muestra (autonomía, tiempo hasta completar, temperatura de la batería, del habitáculo o exterior, potencia de carga, cuentakilómetros, batería de 12 V, puertas, límite de carga), su tema (oscuro, claro, según el sistema o el tema de la app), un color de acento (según el estado de carga, el de la app, el del vehículo o uno propio), cómo se dibuja el estado de carga (arco, anillo, barra o solo el número), autonomía estimada o ideal y qué abre un toque (resumen, vehículo, mapa, carga, batería, programador de climatización, viajes o registros de carga). Además hay nuevos tamaños de widget.
- **Botones del panel en una cuadrícula**: cada uno de los diez botones tiene ahora un lugar fijo en la cuadrícula de 2×5; un lugar vacío sigue vacío en vez de que los vecinos se desplacen. Mantén pulsado un botón y arrástralo a otro lugar para moverlo o intercambiar dos botones; suéltalo donde está para elegir otro comando, como antes. Si prefieres no tener huecos, activa *Distribuir los botones uniformemente* en la configuración del panel y los botones de una fila se reparten su ancho.
- **Vistas en botones**: cualquier vista de *Más* – línea de tiempo, viajes, registros de carga, programador de climatización, consola, configuración del módulo y todas las demás – se puede poner en un botón del panel y se abre con un toque, incluso sin conexión con el vehículo.
- **Preclimatización y carga de 12 V en la línea de tiempo**: con un servidor PyOVMS actual, la preclimatización y la carga de la batería de 12 V a través del convertidor CC/CC aparecen como entradas propias dentro de la parada en la que ocurrieron, con la temperatura del habitáculo, la tensión de 12 V y lo que han costado a la batería de tracción. Una preclimatización que cargó también la batería de 12 V es una sola entrada que muestra ambas cosas, cada una en su propia línea. Se reconocen a partir de las métricas estándar del módulo, es decir, para toda integración de vehículo que las informe. Los filtros de arriba ocultan viajes, cargas o estos eventos por separado.
- **Lugares de carga en el mapa**: *mostrar puntos de carga* agrupa ahora las cargas por lugar. Al alejar el mapa, los lugares cercanos se unen en un marcador con el número de cargas, y al tocarlo se acerca hasta que se separan; los marcadores ya no se superponen. Los cargadores rápidos (CC) son naranjas con un rayo, los lugares de CA azules, y la insignia cuenta las cargas allí. Al tocar un lugar se ven el número de cargas, la energía cargada, la potencia máxima y todas las cargas.
- **Más valores para las tarjetas del panel**: los campos de detalle ofrecen ahora todas las métricas estándar del módulo – también tensiones y temperaturas de celda y el estado del módulo, la red y el servidor – y, en *Específicas del vehículo*, las métricas que comunica la integración de tu vehículo. A una métrica que añades tú le das, bajo su ruta, un nombre corto, una unidad y un icono; sin nombre corto aparece en la tarjeta de estado del vehículo tan compacta como los demás valores. Los campos se guardan por vehículo: los que editas son los del vehículo seleccionado.
- **Tarjeta de estado del vehículo a tu gusto**: la tarjeta del estado de carga ya no lleva título, y su icono aparece ahora justo delante del estado de carga. En campos del panel → *Estado del vehículo* editas la propia tarjeta, tal como la mostrará el panel: añade valores – autonomía, temperatura, potencia, pérdida de carga, tiempos de carga o cualquier otra métrica, también las específicas del vehículo – y toca uno para hacerlo pequeño, mediano o grande, ponerlo junto al estado de carga o bajo la barra y decidir cuándo aparece: aparcado, conduciendo, cargando o generando. Mantén pulsado un valor para arrastrarlo a otro lugar. Un toque en el estado de carga fija su tamaño y su icono. Cada vehículo tiene su propia tarjeta: se edita la del vehículo seleccionado. El botón de los registros de carga ha salido de la tarjeta; pon *Registros de carga* en un botón del panel.
- **Restablecer los campos del panel**: cada pestaña de los campos del panel tiene un botón que la devuelve a los valores predeterminados para el vehículo seleccionado.
- **PIN del vehículo en la configuración del módulo**: el asistente de configuración pide ahora el PIN que el módulo exige para bloquear, desbloquear y el modo valet. Sin él, un módulo recién configurado rechazaba esos comandos.

### Corregido

- **Mover campos del panel**: al mover un campo ya no sube una barra blanca desde abajo; el campo flota bajo el dedo como una tarjeta.
- **Ubicación de una carga**: el punto de carga en el mapa es ahora un alfiler que se alza sobre su sitio; si el coche sigue aparcado allí, los dos símbolos ya no se tapan.
- **Curva de carga**: la escala de temperatura bajo la curva de carga muestra ahora tres valores redondos; los números de los extremos superior e inferior ya no se superponen.
- **Viajes y cargas se desplazan con fluidez**: la página siguiente se carga ahora antes de llegar al final de la lista, en vez de que la lista se detenga abajo y espere bajo un indicador de carga. Si una página no se puede cargar, un botón bajo la lista vuelve a intentarlo.
- **Mapa en una tableta**: el botón de viajes del mapa vuelve a cerrar la lista de viajes junto al mapa, en vez de abrirla otra vez.

## 2.3.4

### Novedades

- **Cronología** (Más → Cronología): viajes y cargas juntos en una sola lista, ordenados por fecha y agrupados por día. Los viajes muestran su vista previa del mapa, las cargas la energía añadida y el SoC ganado; entre ellos, cuánto tiempo estuvo aparcado el vehículo y lo que perdió la batería mientras tanto. Un viaje en curso aparece arriba, y una entrada se puede borrar deslizándola a la izquierda.

### Corregido

- **Registros de carga**: una sesión cuyo SoC inicial no registró el servidor ya no aparece como una carga desde el 0 %. Una carga que todavía se está registrando ya no se puede eliminar deslizando, porque al borrarla se detenía su registro. Una sesión que termina por debajo de su SoC inicial muestra la pérdida como «−2,0 %» en lugar de «+-2,0 %».
- **Viajes y registros de carga**: una entrada ya eliminada en otro sitio –en la cronología o en otro dispositivo– ya no vuelve con un error al deslizarla. La lista de cargas ya no muestra una entrada dos veces si empieza una carga mientras se desplaza, y «En curso» solo aparece en una carga que se está registrando.
- **Viajes**: las vistas previas del mapa ahora también se cargan en un servidor propio con certificado autofirmado, y *Limpiar caché del mapa* también las borra.

## 2.3.3

### Novedades

- **Los viajes en curso** aparecen ahora encima de la lista de viajes, con la distancia, la duración y el consumo hasta el momento; la vista de detalle muestra el recorrido hasta ahora y se actualiza sola.
- **Red móvil** (Más → Configuración del módulo): el PIN de la SIM, el APN, el DNS, el tipo de red, el GPS y el GPS con el coche aparcado se ajustan ahora en la app y no solo en el editor de parámetros. Un PIN corregido levanta el bloqueo que dejó uno erróneo. En el firmware que los admite se añaden la versión de IP y el cortafuegos. El GPS y la hora por GPS están también en **Inicio automático**, junto al módem.
- **Gestión de energía** y — en el smart EQ y el Think City — la **asignación de sensores TPMS** en la página del vehículo; **alertas de robo y aparcacoches** en las notificaciones; la **hora de la actualización automática** en la página del firmware; opciones avanzadas de la conexión al servidor.
- El asistente de configuración activa el **GPS** y la **hora por GPS** en un módulo con módem.
- El **editor de parámetros** conoce los ajustes del Toyota bZ4X/Subaru Solterra, más ajustes del smart EQ, Twingo 3, Volt/Ampera y MG, y tiene valores por defecto corregidos para los intervalos del servidor.

### Corregido

- Una ráfaga de valores entrantes — justo después de conectar, por ejemplo — reescribía el widget de la pantalla de inicio varias veces seguidas con los mismos datos. Eso agotaba el cupo diario de actualizaciones del sistema y el widget dejaba de actualizarse.
- La página del firmware podía indicar como servidor de actualizaciones por defecto uno que el módulo no usa; ahora muestra el del propio módulo, por ejemplo `api.openvehicles.com`.
- El editor de parámetros podía rellenar un valor por defecto pensado para otro firmware — por ejemplo un keepalive de 120 s en lugar de 1740 s. Los valores por defecto siguen ahora al firmware del módulo, y si aún no se conoce su versión, la app se la pregunta al módulo. Los ajustes que el firmware del módulo no lee aparecen marcados.
- La subida del firmware desde el teléfono ya no se ofrece en un firmware que no puede recibirla — antes se quedaba colgada; la página explica ahora por qué falta.
- Cambiar de vehículo vaciaba la lista de notificaciones para siempre. Ahora se conserva: muestra las notificaciones de todos tus vehículos, cada una con el nombre de su vehículo, y se puede filtrar por vehículo. Los push recibidos con la app cerrada o en segundo plano aparecen ahora también en ella.

## 2.3.2

### Novedades

- **Registro en vivo** (Más → Configuración del módulo, conectado al wifi propio del módulo): el registro del módulo según se escribe, con filtro, pausa y un botón que lo guarda en el teléfono o lo comparte — para acotar un problema junto al coche. La app lo graba desde que se conecta, así que también está lo que pasó justo antes de abrir la página.

### Corregido

- Una actualización de firmware que había terminado bien a veces se anunciaba como fallida mientras el módulo ya se reiniciaba con la nueva versión.

## 2.3.1

### Novedades

- **Configura tu módulo desde la app** (Más → Configuración del módulo). Lo que antes exigía la consola o la página web del módulo ahora es una página de ajustes en la app: Wifi, zona horaria, qué se inicia al arrancar, tipo de vehículo y PIN, conexión al servidor, notificaciones y registros. Cada ajuste explica qué hace y muestra el valor de fábrica.
- **Wifi**: ver cómo está conectado el módulo, cambiar de modo, gestionar las redes conocidas y el punto de acceso propio del módulo.
- **Hora y zona horaria**: elegir la zona horaria del módulo por región, para que sus registros y notificaciones lleven la hora correcta.
- **Ubicaciones**: crear y editar los lugares que el módulo reconoce — casa, trabajo, tu cargador — y qué debe ocurrir cuando el coche llega o se va.
- **Diagnóstico**: reinicios y fallos, estado de la red y de la conexión móvil, tarjeta SD — con las acciones correspondientes al lado.
- **Actualización del firmware** desde la app: buscar una versión nueva, instalarla con indicador de progreso, elegir entre el canal estable y el canal edge, y volver a la versión anterior si hace falta. Conectado al Wifi propio del módulo, también puedes instalar un archivo de firmware desde el teléfono.
- **Archivos de registro**: elegir cuánto registra el módulo y guardar el registro en su tarjeta SD. Conectado al Wifi propio del módulo, puedes ver, filtrar, descargar y borrar los archivos de registro.
- La lista de **todos los parámetros de configuración** está ahora en Configuración del módulo.
- **Editor de diseño**: una cuadrícula opcional; actívala en las herramientas y los elementos que arrastres quedarán alineados por su centro.
- **Mapa y editor más despejados**: los botones sobre el mapa y sobre el vehículo se pliegan en un solo botón y aparecen con un fundido cuando los necesitas; tras usarlos se pliegan solos.
- Breves introducciones al abrir por primera vez una de las páginas nuevas.

### Corregido

- La app arranca notablemente más rápido; el mapa se carga después y aun así se abre sobre tu vehículo.
- El recorrido se registra también mientras el mapa no está abierto, y un recorrido largo ya no ralentiza el mapa.
- El mapa a veces se quedaba en la vista del mundo entero tras el arranque.

## 2.3.0

### Novedades

- **Primera configuración más sencilla**: la app pregunta si ya tienes una cuenta y se encarga del resto.
- **Guía de inicio** en la app (Ajustes → Soporte), paso a paso, con el botón de cada paso en su sitio.
- **Copia de seguridad y restauración**: guarda todos tus ajustes y tus propias imágenes de vehículo en un archivo que puedes conservar o compartir.
- **Copia en la nube** de tus ajustes en tu servidor OVMS, si lo admite (PyOVMS 2.4 o más reciente) — automáticamente cada vez que algo cambia, si quieres. Tras iniciar sesión en un teléfono nuevo, la app ofrece restaurarlos.
- **Compatibilidad con servidores OVMS antiguos** que usan el protocolo V2 original.
- **Comandos favoritos** en la pantalla de consola, a un toque.
- **Tu vehículo en el mapa**: elige el icono y el color del marcador.
- **Breves introducciones** al abrir una pantalla por primera vez, señalando lo que es fácil pasar por alto.
- Los valores ya no se muestran con más decimales de los que informa el coche.
- Más ajustes conocidos para el NIU GT Evo y el Renault Zoe (2.ª generación).

### Corregido

- Inicio de sesión sin contraseña en servidores OVMS más recientes (PyOVMS 2.2 o más reciente).
- La introducción del código de dos factores caducaba demasiado pronto.
- Fallo tras restaurar una copia de seguridad.
- Widgets de la pantalla de inicio tras restaurar una copia de seguridad.
- La mayoría de los mensajes de error están ahora traducidos.
