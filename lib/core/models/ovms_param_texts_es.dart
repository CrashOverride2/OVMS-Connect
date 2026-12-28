// Spanish descriptions for the OVMS config parameter catalog.
// Ids: "<param>" for a namespace, "<param>/<key>" for a single instance.

const Map<String, String> ovmsParamTextsEs = {
  'auto':
      "Autoinicialización. Define qué componentes arrancan al encender el módulo.",
  'auto/init':
      "Nivel de autoinicialización: completo, mínimo (solo red básica) o desactivado (solo acceso por USB).",
  'auto/vehicle.type':
      "Código del tipo de vehículo cuyo controlador se carga al arrancar (p. ej. VWUP, RT, NEVO, MGEV).",
  'auto/wifi.mode':
      "Modo WiFi al arrancar: punto de acceso, cliente, ambos o apagado.",
  'auto/wifi.ssid.ap':
      "SSID del punto de acceso que se crea. Por defecto OVMS.",
  'auto/wifi.ssid.client':
      "SSID al que conectarse en modo cliente. Vacío = buscar cualquier red conocida.",
  'auto/modem': "Encender el módem celular al arrancar.",
  'auto/server.v2': "Conectar al servidor V2 al arrancar.",
  'auto/server.v3': "Conectar al servidor MQTT V3 al arrancar.",
  'auto/ota': "Activar la comprobación automática de actualizaciones.",
  'auto/scripting': "Arrancar el motor JavaScript (Duktape) al inicio.",
  'auto/dbc': "Cargar el soporte DBC (base de datos CAN) al arrancar.",
  'auto/egpio': "Activar los GPIO ampliados (MAX7317) al arrancar.",
  'auto/ext12v': "Activar la alimentación externa de 12 V al arrancar.",
  'auto/swcan': "Arrancar el adaptador CAN de un hilo (SWCAN) al inicio.",
  'auto/obd2ecu':
      "Arrancar la emulación de ECU OBD2 en este bus (can1 a can4). Vacío = desactivado.",

  'vehicle':
      "Identidad del vehículo, unidades, supervisión y ajustes de alarma.",
  'vehicle/id':
      "ID del vehículo usado en los temas MQTT y el registro en el servidor. Letras, dígitos y guion.",
  'vehicle/name': "Nombre visible del coche. Opcional.",
  'vehicle/timezone':
      "Zona horaria en formato POSIX TZ, p. ej. CET-1CEST,M3.5.0,M10.5.0/3.",
  'vehicle/timezone_region':
      "Región horaria seleccionada en la interfaz web, p. ej. Europe/Madrid.",
  'vehicle/units.distance': "Unidad de distancia: km o miles.",
  'vehicle/units.distanceshort': "Unidad de distancia corta: meters o feet.",
  'vehicle/units.speed': "Unidad de velocidad: kmph, miph, mps o ftps.",
  'vehicle/units.accel': "Unidad de aceleración: kmphps o miphps.",
  'vehicle/units.accelshort': "Unidad de aceleración corta: mpss o ftpss.",
  'vehicle/units.power': "Unidad de potencia: kw o watts.",
  'vehicle/units.energy': "Unidad de energía: kwh, watthours o megajoules.",
  'vehicle/units.consumption':
      "Unidad de consumo: whpkm, whpmi, kwhp100km, kmpkwh o mipkwh.",
  'vehicle/units.temp': "Unidad de temperatura: celcius o fahrenheit.",
  'vehicle/units.pressure': "Unidad de presión: kpa, pa, psi o bar.",
  'vehicle/units.signal': "Unidad de intensidad de señal: dbm o sq.",
  'vehicle/units.ratio': "Unidad de proporción: percent o permille.",
  'vehicle/units.charge': "Unidad de carga: amphours o kilocoulombs.",
  'vehicle/canwrite':
      "Permitir escritura en el bus CAN. Todas las funciones de control remoto dependen de esto. Equivale a la función 15 de la app.",
  'vehicle/carbits':
      "Máscara de bits con opciones específicas del vehículo. Equivale a la función 14 de la app.",
  'vehicle/can.autooff':
      "Apagar los transceptores CAN automáticamente mientras el coche duerme.",
  'vehicle/stream':
      "Enviar la posición al servidor V2 cada n segundos durante la marcha. 0 = usar el intervalo del servidor.",
  'vehicle/minsoc':
      "Avisar cuando el estado de carga baje de este porcentaje. 0 = desactivado.",
  'vehicle/climate.precondition':
      "Permitir iniciar la climatización previa de forma remota.",
  'vehicle/dbc.can1': "Archivo DBC cargado para el bus CAN 1.",
  'vehicle/dbc.can2': "Archivo DBC cargado para el bus CAN 2.",
  'vehicle/dbc.can3': "Archivo DBC cargado para el bus CAN 3.",
  'vehicle/12v.ref':
      "Tensión de referencia de una batería de 12 V sana, base de los avisos.",
  'vehicle/12v.alert':
      "Caída de tensión por debajo de la referencia que genera una alerta de 12 V.",
  'vehicle/12v.shutdown':
      "Apagar el módulo si la tensión de 12 V se mantiene por debajo de este valor. 0 = desactivado.",
  'vehicle/12v.shutdown_delay':
      "Minutos que la tensión debe permanecer baja antes de apagar el módulo.",
  'vehicle/12v.wakeup':
      "Volver a arrancar el módulo cuando la tensión de 12 V supere este valor. 0 = desactivado.",
  'vehicle/12v.wakeup_interval':
      "Minutos entre comprobaciones de 12 V mientras el módulo está apagado.",
  'vehicle/accel.smoothing':
      "Factor de suavizado de las métricas de aceleración. Más alto = más suave.",
  'vehicle/batpwr.smoothing':
      "Factor de suavizado de la potencia de batería. Más alto = más suave.",
  'vehicle/bms.alerts.enabled':
      "Enviar notificaciones de avisos y alertas por desviación de celdas.",
  'vehicle/bms.dev.voltage.warn':
      "Desviación de tensión de celda en milivoltios que genera un aviso.",
  'vehicle/bms.dev.voltage.alert':
      "Desviación de tensión de celda en milivoltios que genera una alerta.",
  'vehicle/bms.dev.voltage.maxgrad':
      "Cambio máximo plausible de tensión de celda en milivoltios. Los saltos mayores se descartan.",
  'vehicle/bms.dev.voltage.maxsddev':
      "Desviación típica máxima admitida de las tensiones de celda en milivoltios.",
  'vehicle/bms.dev.temp.warn':
      "Desviación de temperatura de celda en grados que genera un aviso.",
  'vehicle/bms.dev.temp.alert':
      "Desviación de temperatura de celda en grados que genera una alerta.",
  'vehicle/bms.log.voltage.interval':
      "Intervalo en segundos para registrar las tensiones de celda. 0 = desactivado.",
  'vehicle/bms.log.temp.interval':
      "Intervalo en segundos para registrar las temperaturas de celda. 0 = desactivado.",
  'vehicle/brakelight.enable':
      "Accionar una luz de freno adicional por un puerto EGPIO durante la regeneración.",
  'vehicle/brakelight.port':
      "Puerto EGPIO al que está conectada la luz de freno.",
  'vehicle/brakelight.on':
      "Deceleración en metros por segundo al cuadrado que enciende la luz de freno.",
  'vehicle/brakelight.off':
      "Deceleración en metros por segundo al cuadrado que apaga la luz de freno.",
  'vehicle/brakelight.basepwr':
      "Potencia base de recuperación en kW que se descuenta antes de evaluar los umbrales.",
  'vehicle/brakelight.ignftbrk':
      "Ignorar la señal del pedal de freno y usar solo la deceleración.",
  'vehicle/gps.sq.good':
      "Calidad de señal GPS en porcentaje considerada buena.",
  'vehicle/gps.sq.bad': "Calidad de señal GPS en porcentaje considerada mala.",
  'vehicle/flatbed.alarmdistance':
      "Distancia en metros que el coche aparcado puede moverse antes de generar una alarma de remolque.",
  'vehicle/flatbed.alarminterval':
      "Minutos entre alarmas de remolque repetidas.",
  'vehicle/flatbed.simcombugdistance':
      "Los saltos de posición mayores que esta distancia en metros se descartan como fallos del GPS del módem.",
  'vehicle/valet.alarmdistance':
      "Distancia en metros que el coche puede recorrer en modo valet antes de la alarma. 0 = desactivado.",
  'vehicle/valet.alarminterval': "Minutos entre alarmas de valet repetidas.",
  'vehicle/tpms.alerts.enabled':
      "Enviar notificaciones de alertas de presión y temperatura de neumáticos.",
  'vehicle/tpms.fl':
      "Posición del sensor asignada a la rueda delantera izquierda.",
  'vehicle/tpms.fr':
      "Posición del sensor asignada a la rueda delantera derecha.",
  'vehicle/tpms.rl':
      "Posición del sensor asignada a la rueda trasera izquierda.",
  'vehicle/tpms.rr': "Posición del sensor asignada a la rueda trasera derecha.",

  'server.v3': "Conexión MQTT (V3). El enlace moderno con la app y la nube.",
  'server.v3/server': "Nombre de host o dirección IP del broker MQTT.",
  'server.v3/user': "Usuario del broker MQTT.",
  'server.v3/port': "Puerto del broker MQTT. Vacío = 1883, o 8883 con TLS.",
  'server.v3/tls': "Cifrar la conexión MQTT con TLS.",
  'server.v3/clientid':
      "ID de cliente MQTT. Se deriva del ID del vehículo si se deja vacío.",
  'server.v3/topic.prefix':
      "Sobrescribir el prefijo de temas. Por defecto ovms/usuario/idvehiculo.",
  'server.v3/updatetime.connected@original':
      "Segundos entre actualizaciones de métricas mientras hay un cliente suscrito. Por defecto 10.",
  'server.v3/updatetime.connected@fork':
      "Segundos entre actualizaciones de métricas mientras hay un cliente suscrito. Por defecto 3.",
  'server.v3/updatetime.idle':
      "Segundos entre actualizaciones de métricas mientras el coche está en reposo.",
  'server.v3/updatetime.on':
      "Segundos entre actualizaciones de métricas mientras el coche está encendido.",
  'server.v3/updatetime.charging':
      "Segundos entre actualizaciones de métricas durante la carga.",
  'server.v3/updatetime.awake':
      "Segundos entre actualizaciones de métricas mientras el coche está despierto pero apagado.",
  'server.v3/updatetime.sendall':
      "Segundos entre envíos completos de todas las métricas. La interfaz web del módulo acepta 60 o más.",
  'server.v3/updatetime.keepalive@original':
      "Intervalo keepalive de MQTT en segundos. Debe ser menor que el tiempo de espera del broker. Por defecto 1740.",
  'server.v3/updatetime.keepalive@fork':
      "Intervalo keepalive de MQTT en segundos. Debe ser menor que el tiempo de espera del broker. Por defecto 120, entre 60 y 65535.",
  'server.v3/updatetime.probe@original':
      "Segundos sin datos del broker antes de que un ping compruebe la conexión; si no hay respuesta, se reconstruye. Solo con liveness.enabled activado. Por defecto 60, al menos 10.",
  'server.v3/updatetime.probe@fork':
      "Segundos sin datos del broker antes de que un ping compruebe la conexión; si no hay respuesta, se reconstruye. Siempre activo. 0 = seguir el keepalive, si no al menos 30.",
  'server.v3/conn.jitter.max':
      "Hasta estos segundos adicionales aleatorios antes de conectar, para que muchos módulos no se reconecten a la vez. Por defecto 5, 0 = ninguno.",
  'server.v3/conn.stable_wait':
      "Segundos que la red debe estar activa antes de la primera conexión. Por defecto 10, al menos 3.",
  'server.v3/liveness.enabled':
      "Hacer ping al broker tras updatetime.probe segundos de silencio y reconstruir la conexión si no responde. Por defecto no.",
  'server.v3/updatetime.immediately':
      "Publicar las métricas de metrics.include.immediately sin esperar el intervalo.",
  'server.v3/updatetime.priority':
      "Publicar las métricas de metrics.priority en un intervalo reducido.",
  'server.v3/metrics.include':
      "Publicar solo estas métricas. Un nombre o prefijo por línea. Vacío = publicar todas.",
  'server.v3/metrics.exclude':
      "No publicar nunca estas métricas. Un nombre o prefijo por línea.",
  'server.v3/metrics.include.immediately':
      "Métricas que se publican en cuanto cambian.",
  'server.v3/metrics.exclude.immediately':
      "Métricas excluidas de la publicación inmediata.",
  'server.v3/metrics.priority':
      "Métricas publicadas en el intervalo prioritario reducido.",
  'server.v3/queue.modified':
      "Número máximo de métricas modificadas publicadas por segundo.",
  'server.v3/queue.sendall':
      "Número máximo de métricas publicadas por segundo durante un envío completo.",
  'server.v3/retain.depth.limit':
      "Limitar la profundidad de retención para que el broker no guarde árboles de métricas profundos.",
  'server.v3/events.legacy_topic':
      "Publicar también los eventos en el tema antiguo, para clientes anteriores.",
  'server.v3/conn.retry.min':
      "Segundos hasta el primer intento de reconexión tras cerrarse la conexión. Se duplica con cada fallo.",
  'server.v3/conn.retry.max':
      "Límite superior en segundos del retardo creciente entre reconexiones.",

  'server.v2': "Conexión al servidor V2 antiguo (protocolo OVMS clásico).",
  'server.v2/server': "Nombre de host o dirección IP del servidor V2.",
  'server.v2/port': "Puerto del servidor V2. Por defecto 6867.",
  'server.v2/tls': "Cifrar la conexión V2 con TLS.",
  'server.v2/paranoid':
      "Modo paranoico: cifrar los datos de extremo a extremo para que el servidor no pueda leerlos.",
  'server.v2/password': "Contraseña de autenticación en el servidor V2.",
  'server.v2/updatetime.connected':
      "Segundos entre actualizaciones mientras una app está conectada.",
  'server.v2/updatetime.idle':
      "Segundos entre actualizaciones mientras el coche está en reposo.",
  'server.v2/timeout.rx':
      "Segundos sin datos recibidos antes de rehacer la conexión.",
  'server.v2/workaround.ios_tpms_display':
      "Para un neumático sin temperatura superior a 1 °C, enviar 1 °C, para que la app iOS antigua muestre al menos su presión.",
  'server.v2/workaround.legacy_field_enc':
      "Sustituir cada coma de las respuestas a comandos y notificaciones por punto y coma, para apps V2 antiguas que cortan en la primera coma.",
  'server.v2/liveness.enabled':
      "Hacer ping al servidor tras el intervalo de prueba sin tráfico entrante y reconectar tras otros 30 s de silencio.",
  'server.v2/updatetime.probe':
      "Segundos sin tráfico entrante antes de que la comprobación haga ping al servidor. Al menos 10.",

  'modem': "Módem celular, SIM, datos móviles y GPS del módem.",
  'modem/apn': "APN de datos móviles de su operador. A menudo internet.",
  'modem/apn.user': "Usuario del APN, si su operador lo requiere.",
  'modem/apn.password': "Contraseña del APN, si su operador la requiere.",
  'modem/pincode': "PIN de la tarjeta SIM. Dejar vacío si la SIM no tiene PIN.",
  'modem/wrongpincode':
      "Indicador de estado: lo activa el firmware tras un PIN rechazado para no bloquear la SIM.",
  'modem/driver':
      "Controlador del módem: auto detecta el módem instalado; SIM5360, SIM7000, SIM7600 o A7670 lo fija. Se lee al encender el módem.",
  'modem/net.type':
      "Tecnología de radio: auto, 2G, 3G o 4G, según lo que admita el módem (SIM5360: sin 4G, SIM7000: sin 3G). El A7670 no tiene radio 3G.",
  'modem/baud':
      "Velocidad UART entre el módulo y el módem: 115200, 230400, 460800 o 921600. Se aplica en cada arranque del módem; una velocidad que el enlace no soporta vuelve a 115200 hasta que cambie el ajuste.",
  'modem/pdp.type': "Tipo de contexto PDP: IP, IPV6 o IPV4V6.",
  'modem/enable.net': "Activar los datos móviles (red IP) por el módem.",
  'modem/enable.sms':
      "Activar la recepción de SMS y los comandos por SMS. Desactivado sin valor, aunque la página web del módulo lo muestre activado.",
  'modem/enable.gps': "Usar el receptor GPS del módulo del módem.",
  'modem/enable.gpstime':
      "Ajustar el reloj del sistema con la señal horaria del GPS. Se aplica la próxima vez que arranque el GPS.",
  'modem/enable.gsmtime':
      "Ajustar el reloj del sistema con la hora de la red móvil (NITZ) cuando no hay hora NTP ni GPS.",
  'modem/enable.autotz':
      "Tomar la zona horaria de la red móvil (NITZ), solo en memoria: la zona horaria guardada no cambia.",
  'modem/gps.parkpause':
      "Minutos tras aparcar hasta apagar el GPS. 0 = no apagarlo nunca.",
  'modem/gps.parkreactivate':
      "Minutos entre reactivaciones del GPS mientras está aparcado. 0 = sin reactivación.",
  'modem/gps.parkreactlock':
      "Minutos que el GPS permanece encendido en cada reactivación para obtener posición.",
  'modem/gps.parkreactawake':
      "Encender el GPS cuando el coche despierta durante la pausa de aparcado. Posición más rápida, más consumo.",
  'modem/gps.parkholiday':
      "Días aparcado tras los cuales el intervalo de reactivación del GPS se multiplica por gps.parkholiday.multi. 0 = desactivado.",
  'modem/gps.parkholiday.multi':
      "Factor aplicado al intervalo de reactivación del GPS en estacionamientos largos. 0 = desactivado.",

  'network': "Pila de red, cortafuegos, DNS y umbrales de calidad de señal.",
  'network/dns':
      "Servidores DNS fijos, separados por espacios, p. ej. 8.8.8.8 8.8.4.4. Vacío = usar DHCP.",
  'network/mac': "Sobrescribir la dirección MAC del WiFi. Solo para expertos.",
  'network/reboot.no.ip':
      "Reiniciar si no se obtiene dirección IP en cinco minutos a pesar de tener buena señal.",
  'network/modem.prefer.on':
      "Usar el módem en lugar del WiFi mientras el vehículo está encendido.",
  'network/conncheck.v2v3':
      "Considerar un enlace en línea solo con el servidor V2/V3 conectado. Vacío = activado mientras haya un servidor V2 o V3 habilitado.",
  'network/ipv6.prefer':
      "Preferir IPv6 sobre IPv4 en las conexiones salientes.",
  'network/ipv6.fallback':
      "Tras fallar una conexión IPv6 con un servidor, usar IPv4 para ese servidor durante estos segundos antes de volver a intentar IPv6. 0 = sin respaldo, seguir con IPv6.",
  'network/ipv6.mtu': "MTU usada en enlaces celulares IPv6.",
  'network/ppp.fsm.timeout':
      "Segundos antes de repetir una solicitud de configuración PPP sin respuesta, de 1 a 6.",
  'network/ppp.lcp.echo':
      "Segundos entre peticiones de eco LCP de PPP que comprueban el enlace móvil. 0 = desactivado.",
  'network/ppp.lcp.fails':
      "Peticiones de eco LCP sin respuesta antes de dar el enlace móvil por perdido.",
  'network/fw.modem':
      "Descartar los paquetes entrantes del enlace celular que no pertenezcan a una conexión iniciada por el módulo. Muy recomendable con IPv6.",
  'network/fw.ping': "Responder a las peticiones ICMP echo entrantes (ping).",
  'network/fw.ports':
      "Puertos TCP entrantes admitidos, separados por espacios, p. ej. 22 80. Vacío = ninguno.",
  'network/fw.log': "Registrar los paquetes descartados por el cortafuegos.",
  'network/wifi.sq.good': "Intensidad WiFi en dBm considerada utilizable.",
  'network/wifi.sq.bad': "Intensidad WiFi en dBm considerada inutilizable.",
  'network/wifi.bad.reconnect':
      "Buscar de inmediato un punto de acceso mejor cuando la señal empeora.",
  'network/wifi.ap.bw': "Ancho de canal del punto de acceso en MHz.",
  'network/wifi.ap2client.enable':
      "Pasar de punto de acceso más cliente a solo cliente cuando no se conecta ningún equipo.",
  'network/wifi.ap2client.timeout':
      "Minutos sin equipos conectados antes de apagar el punto de acceso.",
  'network/wifi.ap2client.notify':
      "Enviar una notificación al apagar el punto de acceso.",
  'network/wifi.scan.tmin':
      "Tiempo mínimo de exploración por canal WiFi en ms.",
  'network/wifi.scan.tmax':
      "Tiempo máximo de exploración por canal WiFi en ms.",
  'network/modem.sq.good': "Intensidad celular en dBm considerada utilizable.",
  'network/modem.sq.bad': "Intensidad celular en dBm considerada inutilizable.",

  'ota': "Actualizaciones de firmware por aire.",
  'ota/server@original':
      "URL del servidor de actualizaciones. Vacío = api.openvehicles.com/firmware/ota.",
  'ota/server@fork':
      "URL del servidor de actualizaciones. Vacío = firmware.turboserv.0-c.de.",
  'ota/tag@original':
      "Etiqueta de versión del canal de actualización: main (estable), edge (desarrollo) o eap (acceso anticipado). Vacío = la etiqueta del firmware instalado.",
  'ota/tag@fork':
      "Etiqueta de versión del canal de actualización: main (estable) o edge (desarrollo). Vacío = la etiqueta del firmware instalado.",
  'ota/auto.hour':
      "Hora del día (0 a 23) para la comprobación automática de actualizaciones.",
  'ota/auto.allow.modem':
      "Permitir descargas de firmware por datos móviles. Puede resultar caro.",
  'ota/http.mru':
      "Estado: última URL de firmware usada en una actualización manual.",
  'ota/vfs.mru':
      "Estado: último archivo de firmware usado en una actualización manual.",
  'ota/parttype.notified':
      "Estado: si ya se ha enviado el aviso sobre el esquema de particiones.",
  'ota/parttype.notifyversion':
      "Estado: versión de firmware a la que se refiere el aviso de particiones.",
  'ota/fallback.enable':
      "Periodo de prueba tras una actualización: si el nuevo firmware se bloquea repetidamente antes de funcionar el tiempo suficiente, el módulo vuelve a arrancar el firmware anterior y envía una alerta ota.fallback.",
  'ota/fallback.crashes':
      "Bloqueos (reinicios por panic o watchdog) durante la prueba tras los cuales se arranca el firmware anterior. 0 = no volver nunca.",
  'ota/fallback.validate':
      "Segundos de funcionamiento ininterrumpido tras los cuales un firmware nuevo se da por bueno y termina la prueba.",
  'ota/auto.rejected':
      "Estado: imagen de actualización automática (versión|tamaño) rechazada o que se bloqueó y no se vuelve a descargar. Elimínela para permitirla de nuevo.",

  'power': "Gestión de energía para reducir el consumo de 12 V al aparcar.",
  'power/enabled':
      "Activar la gestión de energía: apagar módem y WiFi tras un tiempo sin cargar.",
  'power/modemoff_delay': "Horas sin cargar hasta apagar el módem. 0 = nunca.",
  'power/wifioff_delay': "Horas sin cargar hasta apagar el WiFi. 0 = nunca.",
  'power/12v_shutdown_delay':
      "Minutos tras una alerta de la batería de 12 V hasta que el módulo se apaga. 0 = nunca.",
  'power/modemoff_wifi_delay':
      "Minutos con WiFi sin carga de 12 V hasta apagar el módem. 0 = nunca.",
  'power/modem_wifi_fallback':
      "Volver a encender el módem cuando se pierde la conexión WiFi.",
  'power/wifioff_if_disconnected':
      "Apagar el WiFi por el retardo solo mientras no tenga conexión.",
  'power/powersaving.enabled':
      "Ahorro de energía periódico tras días sin encender el vehículo.",
  'power/powersaving.days':
      "Días sin encender el vehículo hasta que empieza el ahorro de energía periódico.",
  'power/powersaving.target':
      "Qué apaga el ahorro de energía periódico: modem, wifi, both o deepsleep.",
  'power/powersaving.interval':
      "Horas entre las fases de actividad del ahorro de energía periódico.",
  'power/powersaving.duration':
      "Minutos de cada fase de actividad del ahorro de energía periódico.",
  'power/powersaving.deepsleep_days':
      "Días de sueño profundo hasta que el ahorro continúa con módem y WiFi. 0 = sin límite.",

  'notify':
      "Enrutado de notificaciones y registro de viajes. Las demás claves de instancia son subtipos de notificación (p. ej. charge.stopped) con un filtro de canales: ovmsv2,ovmsv3 = solo estos, *,-pushover = todos menos estos, - = ninguno.",
  'notify/log.trip.storetime':
      "Días que se conservan los registros de viaje en el servidor. 0 = no registrar.",
  'notify/log.trip.minlength':
      "Longitud mínima del viaje en km antes de enviar un registro.",
  'notify/log.grid.storetime':
      "Días que se conservan los registros de carga y red en el servidor. 0 = no registrar.",
  'notify/report.trip.enable':
      "Enviar un resumen de texto del viaje como notificación al terminar.",
  'notify/report.trip.minlength':
      "Longitud mínima del viaje en km antes de enviar un resumen.",

  'http.server': "Servidor web integrado.",
  'http.server/enable.files':
      "Servir archivos de la tarjeta SD y del almacenamiento interno.",
  'http.server/enable.dirlist':
      "Permitir el listado de directorios en el explorador de archivos.",
  'http.server/docroot': "Directorio raíz del explorador de archivos.",
  'http.server/auth.domain': "Ámbito (realm) de la autenticación HTTP.",
  'http.server/auth.file': "Nombre del archivo htpasswd por directorio.",
  'http.server/auth.global':
      "Proteger todo el acceso a archivos con la contraseña del módulo. Si se desactiva, los directorios sin archivo de autenticación quedan públicos.",
  'http.server/ws.txqueuesize':
      "Tamaño de la cola de envío WebSocket en tramas. Aumentarlo si se pierden actualizaciones.",
  'http.server/ws.auth':
      "Exigir inicio de sesión (cookie de sesión o ?apikey=<contraseña del módulo>) para el WebSocket /msg. Desactivar solo para pantallas kiosco; sin contraseña del módulo no se comprueba nada.",

  'http.plugin':
      "Complementos del servidor web. Las claves de instancia son nombres de complemento y los valores sus puntos de montaje.",

  'password':
      "Almacén de contraseñas. Los valores solo se pueden escribir, no leer.",
  'password/module':
      "Contraseña del módulo para la interfaz web, SSH y telnet. También se usa como contraseña de la API.",
  'password/server.v2': "Contraseña de autenticación en el servidor V2.",
  'password/server.v3': "Contraseña del broker MQTT.",
  'password/pin':
      "PIN del vehículo que exigen algunos comandos de control remoto.",
  'password/changed':
      "Indicador de estado: si la contraseña del módulo se ha cambiado respecto a la predeterminada.",

  'wifi.ssid':
      "Contraseñas de redes WiFi como cliente (solo escritura). Las claves de instancia son los SSID.",
  'wifi.ap':
      "Contraseñas del punto de acceso WiFi (solo escritura). Las claves de instancia son los SSID.",

  'module': "Ajustes del módulo y estado de la configuración inicial.",
  'module/init':
      "Estado del asistente de configuración. Lo escribe el asistente, no editar a mano.",
  'module/cfgversion':
      "Versión del esquema de configuración para las migraciones automáticas. No editar.",
  'module/debug.tasks': "Recopilar estadísticas de CPU y pila por tarea.",
  'module/debug.heap.alert': "Notificar cuando la memoria libre se agote.",
  'module/duktape.heapsize':
      "Memoria en KB reservada para el motor JavaScript. Se aplica tras un reinicio.",

  'system.adc': "Calibración del convertidor analógico-digital.",
  'system.adc/factor12v':
      "Factor de calibración de la medida de 12 V. Aumentarlo si la lectura es demasiado baja.",

  'log':
      "Registro. Añada instancias level.<componente> para fijar el nivel por componente.",
  'log/level': "Nivel de registro predeterminado para todos los componentes.",
  'log/file.enable': "Escribir el registro en un archivo de la tarjeta SD.",
  'log/file.path': "Ruta del archivo de registro, p. ej. /sd/ovms.log.",
  'log/file.maxsize':
      "Tamaño en kB a partir del cual se rota el archivo de registro. 0 = sin rotación.",
  'log/file.keepdays':
      "Días de archivos de registro rotados que se conservan. 0 = conservar todos.",
  'log/file.syncperiod':
      "Número de líneas de registro entre escrituras a la tarjeta SD. 0 = escribir cada línea.",
  'log/poller.timers':
      "Registrar la actividad de los temporizadores del sondeo CAN. Muy verboso.",

  'sdcard': "Ranura de tarjeta SD.",
  'sdcard/automount': "Montar la tarjeta SD automáticamente al insertarla.",
  'sdcard/maxfreq.khz':
      "Frecuencia máxima del bus SD en kHz. Reducirla si la tarjeta no es fiable.",

  'pushover':
      "Notificaciones Pushover. Añada instancias np.<tipo> y ep.<evento> para asignar prioridades.",
  'pushover/enable': "Activar las notificaciones Pushover.",
  'pushover/user_key': "Su clave de usuario de Pushover, unos 30 caracteres.",
  'pushover/token':
      "Token de aplicación de su app de Pushover, unos 30 caracteres.",
  'pushover/retry':
      "Segundos entre repeticiones de mensajes de emergencia sin confirmar.",
  'pushover/expire':
      "Segundos tras los cuales caduca un mensaje de emergencia sin confirmar.",
  'pushover/sound.normal': "Sonido de los mensajes de prioridad normal.",
  'pushover/sound.high': "Sonido de los mensajes de prioridad alta.",
  'pushover/sound.emergency':
      "Sonido de los mensajes de prioridad de emergencia.",
  'pushover/np.alert':
      "Prioridad de Pushover para notificaciones de alerta, de -2 (mínima) a 2 (emergencia). Vacío = no se envían.",
  'pushover/np.info':
      "Prioridad de Pushover para notificaciones informativas, de -2 (mínima) a 2 (emergencia). Vacío = no se envían.",
  'pushover/np.error':
      "Prioridad de Pushover para notificaciones de error, de -2 (mínima) a 2 (emergencia). Vacío = no se envían.",

  'ssh.server': "Almacén de la clave de host del servidor SSH.",
  'ssh.server/key':
      "Clave privada de host SSH generada. La gestiona el firmware, no editar.",
  'ssh.info': "Información del servidor SSH.",
  'ssh.info/fingerprint':
      "Huella de la clave de host SSH. Compárela en el primer inicio de sesión.",
  'ssh.keys':
      "Claves públicas SSH autorizadas. Las claves de instancia son nombres de usuario y los valores las claves públicas.",

  'egpio': "GPIO ampliados (expansor MAX7317).",
  'egpio/monitor.ports':
      "Entradas EGPIO a supervisar, separadas por espacios. Los cambios generan eventos.",
  'egpio/monitor.interval':
      "Intervalo de sondeo de los puertos supervisados en ms.",

  'dbc': "Soporte de bases de datos CAN (DBC).",
  'dbc/autodirs':
      "Directorios en los que se buscan archivos DBC al arrancar, separados por espacios.",

  'obd2ecu':
      "Emulación de ECU OBD2: exponer las métricas a un lector OBD2 externo.",
  'obd2ecu/autocreate':
      "Crear automáticamente las asignaciones de PID a partir de las métricas del vehículo activo.",
  'obd2ecu/private':
      "Ocultar el VIN y otros datos identificativos en las respuestas emuladas.",
  'obd2ecu.map':
      "Asignación de PID OBD2 a métrica. Las claves de instancia son PID y los valores nombres de métrica.",

  'plugin': "Almacén de complementos.",
  'plugin/repo.refresh':
      "Segundos entre actualizaciones de los repositorios de complementos. 0 = solo manual.",
  'plugin.repos':
      "Repositorios de complementos. Las claves de instancia son nombres y los valores sus URL.",
  'plugin.enabled':
      "Complementos activados explícitamente. Las claves de instancia son nombres de complemento.",
  'plugin.disabled':
      "Complementos desactivados explícitamente. Las claves de instancia son nombres de complemento.",

  'can': "Marco CAN: ajustes del registrador CAN.",
  'can/log.events_filters':
      "Eventos registrados en los registros CAN, separados por comas, se admiten comodines.",
  'can/log.metrics_filters':
      "Métricas registradas en los registros CAN, separadas por comas, se admiten comodines.",
  'can/log.queuesize':
      "Tamaño de la cola del registro CAN en entradas (tramas y eventos registrados). Se aplica a los registradores iniciados después.",
  'can/log.monitor.maxrate':
      "Máximo de líneas de tramas CAN por segundo que muestra el registrador monitor; las demás se cuentan y resumen. 0 = sin límite.",
  'tpms':
      "Juegos de neumáticos TPMS (p. ej. verano, invierno): los ID de sensor de cada juego, guardados por los comandos tpms. Clave de instancia = nombre del juego.",
  'locations':
      "Ubicaciones geográficas: latitud,longitud,radio en m, seguidos de las acciones al entrar y al salir. Clave de instancia = nombre de la ubicación.",
  'usr':
      "Espacio de nombres libre para complementos y scripts. Use un prefijo de clave único.",

  'xcb': "Chevrolet Bolt EV / Opel Ampera-e.",
  'xcb/use_swcan_adapter':
      "Hay instalado un módulo externo MCP2515 más TH8056 que se usa como CAN4.",
  'xcb/extended_wakeup': "Usar la secuencia de despertado ampliada del coche.",
  'xcb/notify_va_metrics':
      "Enviar las métricas específicas del vehículo como notificaciones.",
  'xcb/preheat.max_time':
      "Tiempo máximo de precalentamiento o prerrefrigeración en minutos. Solo se aplica con anulación del BCM.",
  'xcb/preheat.override_bcm':
      "Anular la unidad de carrocería para prolongar el precalentamiento.",
  'xcb/range.km':
      "Autonomía en km a plena carga usada para la autonomía ideal. 0 = automático.",

  'xva': "Chevrolet Volt / Opel Ampera.",
  'xva/use_swcan_adapter':
      "Hay instalado un módulo externo MCP2515 más TH8056 que se usa como CAN4.",
  'xva/extended_wakeup': "Usar la secuencia de despertado ampliada del coche.",
  'xva/notify_va_metrics':
      "Enviar las métricas específicas del vehículo como notificaciones.",
  'xva/preheat.max_time':
      "Tiempo máximo de precalentamiento o prerrefrigeración en minutos. Solo se aplica con anulación del BCM.",
  'xva/preheat.override_bcm':
      "Anular la unidad de carrocería para prolongar el precalentamiento.",
  'xva/range.km':
      "Autonomía en km a plena carga usada para la autonomía ideal. 0 = automático.",
  'xva/battery.capacity':
      "Capacidad útil de la batería en kWh. 0 = derivarla de la capacidad que informa el coche.",
  'xva/soc.source':
      "Escala que alimenta el estado de carga: displayed (cuadro de mandos) o raw (nivel real de la batería).",
  'xva/control.enabled':
      "Activar el control del arranque y parada del motor, el maletero y las ventanillas.",
  'xva/chargelimit.enabled': "Pausar la carga al alcanzar el límite de carga.",
  'xva/chargelimit.soc':
      "Límite de carga en porcentaje. La carga se reanuda si el nivel baja más de un 2 por ciento por debajo.",
  'xva/chargelimit.source':
      "Escala con la que se mide el límite de carga: raw (nivel real de la batería) o displayed (cuadro de mandos).",
  'xva/chargelimit.location':
      "Aplicar el límite de carga solo en esta ubicación. Vacío = en todas partes.",
  'xva/chargelimit.maxdefer':
      "Intentos por sesión de carga antes de que el límite de carga desista y genere una alerta.",
  'xva/chargelimit.notify':
      "Notificar cuando el límite de carga pausa la carga.",
  'xva/chargelimit.debug':
      "Registrar cada trama de control de carga enviada. Solo para depuración.",
  'xva/chargelimit.unclear':
      "Estado: el coche aún debe volver a la carga inmediata, lo fija el módulo.",
  'xva/modelyear':
      "Estado: año del modelo obtenido del VIN, lo fija el módulo.",

  'xhi': "Hyundai Ioniq (vFL, por OBD2).",
  'xhi/range.ideal': "Autonomía máxima ideal en km de una batería nueva.",
  'xhi/range.user': "Su autonomía de referencia en km a plena carga.",
  'xhi/range.smoothing':
      "Factor de suavizado de la estimación de autonomía. Más alto = más suave.",
  'xhi/ctp.soclimit':
      "Estado de carga objetivo en porcentaje para estimar el tiempo hasta el final.",
  'xhi/ctp.maxpower':
      "Límite de potencia de carga en kW para estimar el tiempo hasta el final. 0 = sin límite.",
  'xhi/notify.charge.delay.ccs':
      "Segundos tras iniciarse una carga en CC (CCS) antes de notificar.",
  'xhi/notify.charge.delay.type2':
      "Segundos tras iniciarse una carga en CA (tipo 2) antes de notificar.",
  'xhi/tpms.pressure.warn':
      "Presión de neumático en kPa igual o inferior a la cual se genera un aviso.",
  'xhi/tpms.pressure.alert':
      "Presión de neumático en kPa igual o inferior a la cual se genera una alerta.",
  'xhi/tpms.temp.warn':
      "Temperatura de neumático en grados C igual o superior a la cual se genera un aviso.",
  'xhi/tpms.temp.alert':
      "Temperatura de neumático en grados C igual o superior a la cual se genera una alerta.",

  'xiq': "Hyundai Ioniq 5 y Kia EV6.",
  'xiq/canwrite':
      "Permitir escritura CAN. Todas las funciones de control dependen de esto.",
  'xiq/leftDrive':
      "Coche con volante a la izquierda. Desactivar para volante a la derecha.",
  'xiq/cap_act_kwh':
      "Sobrescribir la capacidad útil de la batería nueva, en kWh enteros (un valor superior a 10000 se toma como Wh). Vacío o 0 = según la disposición de celdas.",
  'xiq/maxrange':
      "Autonomía en km que suele alcanzar al 100 por ciento de carga y 20 grados C.",
  'xiq/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xiq/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xiq/notify.charge.delay.ccs':
      "Segundos tras iniciarse una carga en CC (CCS) antes de notificar.",
  'xiq/notify.charge.delay.type2':
      "Segundos tras iniciarse una carga en CA (tipo 2) antes de notificar.",
  'xiq/poll_subtick':
      "Sondear varias veces por segundo para actualizar las métricas más rápido.",

  'xkn': "Kia e-Niro y Hyundai Kona EV.",
  'xkn/canwrite':
      "Permitir escritura CAN. Todas las funciones de control dependen de esto.",
  'xkn/leftDrive':
      "Coche con volante a la izquierda. Desactivar para volante a la derecha.",
  'xkn/consoleKilometers':
      "El cuentakilómetros del coche muestra kilómetros. Desactivar para millas.",
  'xkn/cap_act_kwh':
      "Capacidad útil de la batería nueva, en Wh pese al nombre de la clave.",
  'xkn/maxrange':
      "Autonomía en km que suele alcanzar al 100 por ciento de carga y 20 grados C.",
  'xkn/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xkn/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",

  'xks': "Kia Soul EV.",
  'xks/canwrite':
      "Permitir escritura CAN. Todas las funciones de control dependen de esto.",
  'xks/remote_charge_port':
      "Abrir la trampilla de carga con el botón de mantener del mando.",
  'xks/cap_act_kwh':
      "Capacidad útil de la batería nueva, en Wh pese al nombre de la clave.",
  'xks/maxrange':
      "Autonomía en km que suele alcanzar al 100 por ciento de carga y 20 grados C.",
  'xks/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xks/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",

  'xtc': "Think City.",
  'xtc/canwrite':
      "Permitir escritura CAN. La página web del módulo lo guarda; el firmware actual no lo utiliza.",
  'xtc/remote_charge_port':
      "Abrir la trampilla de carga con el botón de mantener del mando. La página web del módulo lo guarda; el firmware actual no lo utiliza.",
  'xtc/cap_act_kwh':
      "Capacidad útil de la batería nueva, en Wh pese al nombre de la clave. El firmware actual no lo lee.",
  'xtc/maxrange':
      "Autonomía en km que suele alcanzar al 100 por ciento de carga y 20 grados C. El firmware actual no lo lee.",
  'xtc/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado. El firmware actual no lo lee.",
  'xtc/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado. El firmware actual no lo lee.",

  'xme': "Maxus eUniq 5 y 6.",
  'xme/suffrange':
      "Notificar al alcanzar esta autonomía en km. 0 = desactivado.",
  'xme/suffsoc':
      "Notificar al alcanzar este estado de carga en porcentaje. 0 = desactivado.",

  'xmg': "MG ZS EV, MG5, MG4 y Maxus eDeliver 3.",
  'xmg/caninterface':
      "Bus CAN al que está conectado el coche, de 1 a 4. Equivale a la función 10 de la app.",
  'xmg/bmstype':
      "Firmware del BMS: 0 original, 1 actualizado, 2 actualizado pero el SoC no llega al 100 por ciento.",
  'xmg/bmsval':
      "Versión numérica del BMS, se fija junto con el tipo de BMS. Sin valor, el módulo usa 1; su página web muestra 0.",
  'xmg/vehtype':
      "Variante del modelo: MG5 0 = 49 kWh, 1 = 57 kWh; MG4 0 = 51 kWh, 1 = 64 kWh, 2 = 77 kWh.",
  'xmg/vehval': "Variante numérica del vehículo derivada de la selección.",
  'xmg/bms.dod.lower':
      "Valor bruto de SoC del BMS (en décimas de porcentaje) tomado como 0 por ciento. En el ZS EV se fija según el tipo de BMS; un MG4 escribe 25 en cada arranque.",
  'xmg/bms.dod.upper':
      "Valor bruto de SoC del BMS (en décimas de porcentaje) tomado como 100 por ciento. En el ZS EV se fija según el tipo de BMS; un MG4 escribe 930 en cada arranque.",
  'xmg/polling.manual':
      "1 = sondear el coche solo cuando el sondeo se active manualmente, 0 = automático. El MG4 y el MG5 fijan 1 en cada arranque.",
  'xmg/suffrange':
      "Notificar al alcanzar esta autonomía, en km o millas según vehicle units.distance. 0 = desactivado.",
  'xmg/suffsoc':
      "Notificar al alcanzar este estado de carga en porcentaje. 0 = desactivado.",

  'xmi': "Mitsubishi i-MiEV, Peugeot iOn y Citroen C-Zero.",
  'xmi/oldheater':
      "Calefactor de primera generación, montado en coches hasta 2011 incluido.",
  'xmi/newcell':
      "Batería de 80 celdas, montada en Peugeot iOn y Citroen C-Zero cuyo VIN empieza por VF y tiene una Y en la octava posición.",

  'xnevo': "NIU MQi GT EVO y GT 100.",
  'xnevo/rangeideal': "Autonomía ideal en km en uso diario, de 10 a 100.",
  'xnevo/cap_user@original':
      "Capacidad en Ah por batería, de 10 a 200. Por defecto 26.",
  'xnevo/cap_user@fork':
      "Capacidad en Ah por batería, de 10 a 200. 0 = usar la capacidad nominal que indican las propias baterías (26 Ah en un pack original).",
  'xnevo/soh_user@original':
      "Estado de salud propio en porcentaje, de 30 a 100. Por defecto 100.",
  'xnevo/soh_user@fork':
      "Estado de salud propio en porcentaje, de 30 a 100. 0 = usar el valor del BMS.",
  'xnevo/gps_source':
      "Fuente de posición: modem (GPS del módulo) o can (posición del scooter).",
  'xnevo/gpslog_interval':
      "Intervalo en segundos de los registros GPS almacenados, de 1 a 3600. 0 = desactivado.",
  'xnevo/dash_send':
      "Mostrar la celda más caliente de cada batería en la vista meteorológica del cuadro con el contacto dado. Requiere un firmware de ECU parcheado.",
  'xnevo/wx_send':
      "Mostrar el pronóstico del tiempo (Open-Meteo, a través del módem) en la vista meteorológica del cuadro. Envía la posición redondeada a un tercero. Requiere un firmware de ECU parcheado.",
  'xnevo/dash_cycle':
      "Segundos que se mantiene cada vista en el cuadro cuando temperaturas del pack y pronóstico están ambos activados, de 2 a 120.",
  'xnevo/wx_interval':
      "Minutos entre dos descargas del pronóstico, de 10 a 360. Salir de la zona del pronóstico (20 km) adelanta la siguiente.",
  'xnevo/wx_wind':
      "Velocidad de las ráfagas en km/h a partir de la cual el icono de viento fuerte sustituye al icono del tiempo, de 20 a 150. 0 = desactivado.",

  'xnl': "Nissan Leaf y e-NV200.",
  'xnl/canwrite':
      "Permitir escritura CAN. La calefacción remota y funciones similares dependen de esto.",
  'xnl/modelyear':
      "Año del modelo. Determina el formato de los mensajes CAN, que varía entre años.",
  'xnl/ze1': "Modelo ZE1. Usa una estructura CAN distinta de ZE0 y AZE0.",
  'xnl/cabintempoffset':
      "Corrección en grados C aplicada al sensor de temperatura interior.",
  'xnl/cfg_ev_request_port@original':
      "Puerto EGPIO conectado a la línea de solicitud de activación del sistema EV. Sin valor se lee el puerto 0, aunque la página web del módulo muestra 1.",
  'xnl/cfg_ev_request_port@fork':
      "Puerto EGPIO conectado a la línea de solicitud de activación del sistema EV. Por defecto 1.",
  'xnl/command.wakeup': "Permitir despertar el coche por CAN.",
  'xnl/autocharge': "Iniciar la carga automáticamente al conectar el cable.",
  'xnl/maxGids': "Gids de una batería nueva, base del cálculo de capacidad.",
  'xnl/newCarAh': "Capacidad de una batería nueva en Ah.",
  'xnl/whPerGid': "Vatios hora por gid para el cálculo de energía.",
  'xnl/kmPerKWh': "Consumo supuesto en km por kWh para estimar la autonomía.",
  'xnl/speeddivisor': "Divisor aplicado al valor bruto de velocidad del CAN.",
  'xnl/soc.newcar':
      "Calcular el estado de carga sobre la capacidad de coche nuevo en lugar de la actual.",
  'xnl/soc.newcar.capacity':
      "Usar la capacidad de coche nuevo para calcular el estado de carga.",
  'xnl/soh.newcar':
      "Calcular el estado de salud sobre la capacidad de coche nuevo.",
  'xnl/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xnl/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xnl/suffrangecalc':
      "Autonomía usada para la comprobación: ideal o est (estimada).",
  'xnl/rangedrop':
      "Notificar o reiniciar la carga cuando la autonomía caiga estos km por debajo del objetivo. 0 = desactivado.",
  'xnl/socdrop':
      "Notificar o reiniciar la carga cuando el estado de carga caiga estos puntos por debajo del objetivo. 0 = desactivado.",
  'xnl/minrange':
      "Notificar o detener la descarga a esta autonomía en km. 0 = desactivado.",
  'xnl/minsoc':
      "Notificar o detener la descarga a este estado de carga en porcentaje. 0 = desactivado.",

  'xrt': "Renault Twizy.",
  'xrt/canwrite':
      "Permitir escritura CAN. Todas las funciones de control dependen de esto.",
  'xrt/type': "Tipo de controlador SEVCON: SC80GB45 o SC45GB80.",
  'xrt/autoreset':
      "Permitir reiniciar el ajuste SEVCON pulsando D-N-R tres veces en STOP.",
  'xrt/autopower':
      "Ajustar automáticamente el límite de potencia al estado de la batería.",
  'xrt/console': "Hay conectada una pantalla SimpleConsole.",
  'xrt/kickdown': "Activar la función kickdown.",
  'xrt/kd_threshold':
      "Sensibilidad del kickdown. Valor menor = mayor sensibilidad general.",
  'xrt/kd_compzero':
      "Compensación del kickdown. Valor menor = mayor sensibilidad a alta velocidad.",
  'xrt/cap_nom_ah': "Capacidad útil de una batería nueva en Ah.",
  'xrt/cap_act_prc': "Capacidad actual en porcentaje de la capacidad nominal.",
  'xrt/maxrange':
      "Autonomía en km que suele alcanzar al 100 por ciento de carga y 20 grados C.",
  'xrt/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xrt/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xrt/chargemode': "Modo de carga predeterminado. 0 = estándar.",
  'xrt/chargelevel':
      "Límite de potencia de carga predeterminado. 0 = sin límite.",
  'xrt/gpslogint':
      "Intervalo en segundos de los registros GPS durante la marcha. 0 = desactivado.",
  'xrt/cell_volt_min':
      "Tensión de celda considerada vacía, base de la escala de SoC.",
  'xrt/cell_volt_max':
      "Tensión de celda considerada llena, base de la escala de SoC.",
  'xrt/motor_rpm_rated':
      "Régimen nominal del motor en rpm para los perfiles de ajuste.",
  'xrt/motor_trq_breakdown':
      "Par de vuelco del motor en Nm para los perfiles de ajuste.",
  'xrt/profile_user': "Perfil de ajuste SEVCON seleccionado, de 0 a 3.",
  'xrt/profile_cfgmode':
      "Perfil sobre el que actúa el modo de configuración. Lo gestiona el firmware.",
  'xrt/profile_buttons':
      "Perfiles accesibles con los botones de la consola, separados por comas.",
  'xrt/aux_charger_port': "Puerto EGPIO que activa el cargador auxiliar.",
  'xrt/aux_fan_port': "Puerto EGPIO que activa el ventilador auxiliar.",
  'xrt/lock_on': "Límite de velocidad en km/h con el coche bloqueado.",
  'xrt/valet_on': "Kilometraje en el que se activó el modo valet.",
  'xrt/dtc_autoreset':
      "Borrar automáticamente los códigos de avería guardados.",

  'xrt32': "Renault Twingo III Fase 2 (eléctrico).",
  'xrt32/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xrt32/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xrt32/full.km':
      "Autonomía en km a plena carga usada para la autonomía ideal, 126 WLTP o 155 NEDC.",
  'xrt32/cell_interval_drv':
      "Intervalo en segundos de la supervisión de celdas durante la marcha. Se guarda, pero el Twingo no lo usa por ahora.",
  'xrt32/cell_interval_chg':
      "Intervalo en segundos de la supervisión de celdas durante la carga. Se guarda, pero el Twingo no lo usa por ahora.",
  'xrt32/resettrip':
      "Reiniciar los contadores de viaje al empezar a cargar en vez de al empezar a conducir.",
  'xrt32/resettotal':
      "Reiniciar los kWh por 100 km calculados al encender el coche. Se desactiva tras el reinicio.",
  'xrt32/reset.notify':
      "Enviar una notificación con los valores del viaje al reiniciar.",
  'xrt32/extended.stats':
      "Mostrar estadísticas ampliadas con datos de mantenimiento y viaje. No recomendado para la app de iOS.",
  'xrt32/12v.charge':
      "Cargar la batería de 12 V cuando se genere una alerta de baja tensión.",
  'xrt32/modem.check': "Reiniciar el módem cuando se pierda la conexión WiFi.",
  'xrt32/unlock.warning':
      "Avisar cuando el coche lleve diez minutos aparcado sin bloquear.",
  'xrt32/door.warning':
      "Avisar cuando el coche lleve diez minutos aparcado con las puertas abiertas.",
  'xrt32/park.timeout':
      "Segundos aparcado antes de comprobar los avisos de coche sin bloquear y puertas abiertas.",
  'xrt32/tpms.temp': "Mostrar las temperaturas de los neumáticos.",
  'xrt32/led': "Mostrar el estado de conexión en los LED de estado EGPIO.",
  'xrt32/calc.adcfactor':
      "Recalcular automáticamente el factor ADC de 12 V con la tensión leída por CAN.",
  'xrt32/adc.samples':
      "Número de muestras del ADC promediadas para la calibración de 12 V.",
  'xrt32/climate.notify':
      "Enviar una notificación al iniciarse la preclimatización.",
  'xrt32/precond.mode':
      "Método de climatización previa: can (clima del coche), dieselheater (calefactor) o both (ambos).",
  'xrt32/dieselheater.egpio':
      "Puerto EGPIO que activa el calefactor de gasóleo.",
  'xrt32/dieselheater.input.egpio':
      "Entrada EGPIO para la señal de retorno del calefactor.",
  'xrt32/ignition.trigger':
      "Pulsar un puerto EGPIO durante un segundo, cinco segundos después de dar el contacto.",
  'xrt32/ignition.egpio': "Puerto EGPIO usado para el pulso de contacto.",
  'xrt32/lock.byte': "Bytes CAN en bruto del comando de bloqueo.",
  'xrt32/unlock.byte': "Bytes CAN en bruto del comando de desbloqueo.",
  'xrt32/indicator':
      "Hacer parpadear los intermitentes tras una orden de bloqueo o desbloqueo.",
  'xrt32/indicator.byte':
      "Bytes CAN en bruto (hex) de la petición de parpadeo.",

  'xrz': "Renault Zoe Fase 1 y Kangoo Z.E.",
  'xrz/canwrite':
      "Permitir escritura CAN y sondeo OBD. Algunas funciones dependen de esto.",
  'xrz/vehicle.type': "Vehículo: 0 Zoe R240 (Ph1), 1 Kangoo.",
  'xrz/battcapacity': "Capacidad de la batería en Wh.",
  'xrz/rangeideal': "Autonomía ideal en km a plena carga.",
  'xrz/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xrz/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xrz/enable_egpio':
      "Usar los puertos EGPIO 3, 4 y 5 para Homelink 1 a 3 en vez de para la climatización.",
  'xrz/reset.trip.charge':
      "Reiniciar los contadores de viaje al empezar a cargar en vez de al empezar a conducir.",

  'xrz2': "Renault Zoe Fase 2.",
  'xrz2/vCanEnabled':
      "El bus V-CAN está pinchado y conectado a CAN1. Con solo OBD, dejarlo desactivado.",
  'xrz2/battcapacity': "Capacidad de la batería en Wh.",
  'xrz2/rangeideal': "Autonomía esperada en km a plena carga.",
  'xrz2/UseBMScalculation@original':
      "Tomar la energía cargada en cada sesión y la consumida y recuperada en un viaje de los contadores del BMS, en lugar de integrarlas en el módulo a partir de la tensión y la corriente de la batería.",
  'xrz2/UseBMScalculation@fork':
      "Tomar la energía cargada en cada sesión y la consumida y recuperada en un viaje de los contadores del BMS, en lugar de integrarlas en el módulo a partir de la tensión y la corriente de la batería.",
  'xrz2/coming_home_enabled':
      "Mantener los faros encendidos 30 segundos tras bloquear, si estaban encendidos antes.",
  'xrz2/remote_climate_enabled':
      "Reutilizar el botón de luces del mando para iniciar la climatización.",
  'xrz2/alt_unlock_cmd':
      "Usar el comando de desbloqueo alternativo si el coche no responde al estándar.",
  'xrz2/hfm.rke_code':
      "Identidad del mando, que el módulo aprende de los botones de desbloqueo y de maletero de una llave auténtica y usa en los comandos de mando que envía él mismo (bloquear, desbloquear, luces). 0 = aún no aprendida: se usa la identidad conocida de la variante del vehículo. Vaciar para que se aprenda de nuevo.",
  'xrz2/pv_charge_notification':
      "Modo fotovoltaico: suprimir las notificaciones de inicio y fin de carga y enviar un resumen al desconectar.",
  'xrz2/dtc_autoscan':
      "Leer los códigos de avería de todas las ECU conocidas 30 segundos después de dar el contacto y tras el inicio de la carga. Los DTC nuevos confirmados se envían como alerta.",
  'xrz2/dtc_known':
      "DTC ya notificados, mantenidos por el módulo («ECU:código», separados por espacios). Vaciar para que todos los DTC actuales se notifiquen de nuevo.",
  'xrz2/chargeport_egpio': "Puerto EGPIO que abre la trampilla de carga.",
  'xrz2/chargeport_ignore_state':
      "Ignorar el estado notificado de la trampilla y permitir siempre el comando.",
  'xrz2/auto_12v_recharge_enabled':
      "Arrancar el convertidor CC/CC automáticamente cuando la tensión de 12 V baje con el coche bloqueado y sin cargar.",
  'xrz2/auto_12v_threshold':
      "Tensión por debajo de la cual empieza la recarga automática de 12 V.",
  'xrz2/dcdc_after_ignition_time':
      "Minutos que el convertidor CC/CC sigue funcionando tras quitar el contacto. Reduce el desgaste de los contactores.",
  'xrz2/dcdc_soc_limit@original':
      "Detener el convertidor CC/CC cuando la batería de tracción baje a este estado de carga. Sin valor, el módulo usa 50; su página web muestra 80.",
  'xrz2/dcdc_soc_limit@fork':
      "Detener el convertidor CC/CC cuando la batería de tracción baje a este estado de carga.",
  'xrz2/dcdc_time_limit':
      "Detener el convertidor CC/CC tras estos minutos. 0 = solo al alcanzar el límite de SoC.",
  'xrz2/auto_ptc_enabled':
      "Encender los calefactores PTC automáticamente cuando la temperatura exterior esté en el rango configurado.",
  'xrz2/auto_ptc_temp_min':
      "Encender los PTC por encima de esta temperatura exterior en grados C.",
  'xrz2/auto_ptc_temp_max':
      "Encender los PTC por debajo de esta temperatura exterior en grados C.",
  'xrz2/ignition_trigger_enabled':
      "Pulsar un puerto EGPIO durante un segundo, cinco segundos después de dar el contacto.",
  'xrz2/ignition_trigger_egpio':
      "Puerto EGPIO usado para el pulso de contacto.",
  'xrz2/awake_alert_time':
      "Minutos que el V-CAN puede seguir activo con el contacto quitado y sin motivo antes de enviar una alerta (una centralita que no se duerme descarga la batería de 12 V). 0 = desactivado, máximo 240.",

  'xrk3': "Renault Kangoo de 3.ª generación, E-Tech Electric.",
  'xrk3/rangeideal': "Autonomía esperada en km a plena carga.",
  'xrk3/UseBMScalculation':
      "Tomar la energía cargada en cada sesión del contador de energía del BMS, en lugar de integrarla en el módulo a partir de la tensión y la corriente de la batería.",
  'xrk3/hfm.rke_code':
      "Identidad del mando, que el módulo aprende de los botones de desbloqueo y de maletero de una llave auténtica y usa en los comandos de mando que envía él mismo (bloquear, desbloquear, luces). 0 = aún no aprendida: se usa la identidad conocida de la variante del vehículo. Vaciar para que se aprenda de nuevo.",
  'xrk3/coming_home_enabled':
      "Tras bloquear, encender los faros mediante la función de luces del mando durante unos 30 segundos, si la luz de cruce estaba encendida al quitar el contacto.",
  'xrk3/remote_climate_enabled':
      "Reutilizar el botón de luces del mando para iniciar la climatización. Una pulsación en los 30 segundos siguientes a la anterior se ignora.",
  'xrk3/pv_charge_notification':
      "Modo fotovoltaico: suprimir las notificaciones de inicio y fin de carga y enviar un resumen al desconectar.",
  'xrk3/dtc_autoscan':
      "Leer los códigos de avería de todas las ECU conocidas 30 segundos después de dar el contacto y tras el inicio de la carga. Los DTC nuevos confirmados se envían como alerta.",
  'xrk3/dtc_known':
      "DTC ya notificados, mantenidos por el módulo («ECU:código», separados por espacios). Vaciar para que todos los DTC actuales se notifiquen de nuevo.",
  'xrk3/chargeport_egpio': "Puerto EGPIO que abre la trampilla de carga.",
  'xrk3/chargeport_ignore_state':
      "Ignorar el estado notificado de la trampilla y permitir siempre el comando.",
  'xrk3/auto_12v_recharge_enabled':
      "Arrancar el convertidor CC/CC automáticamente cuando la tensión de 12 V baje sin contacto, sin cargar y sin preclimatización en curso.",
  'xrk3/auto_12v_threshold':
      "Tensión por debajo de la cual empieza la recarga automática de 12 V, de 11,0 a 14,0.",
  'xrk3/dcdc_after_ignition_time':
      "Minutos que el convertidor CC/CC sigue funcionando tras quitar el contacto, de 0 a 60. Reduce el desgaste de los contactores.",
  'xrk3/dcdc_soc_limit':
      "Detener el convertidor CC/CC cuando la batería de tracción baje a este estado de carga, de 5 a 100.",
  'xrk3/dcdc_time_limit':
      "Detener el convertidor CC/CC tras estos minutos. 0 = solo al alcanzar el límite de SoC.",
  'xrk3/ignition_trigger_enabled':
      "Pulsar un puerto EGPIO durante un segundo, cinco segundos después de dar el contacto.",
  'xrk3/ignition_trigger_egpio':
      "Puerto EGPIO usado para el pulso de contacto.",
  'xrk3/awake_alert_time':
      "Minutos que el V-CAN puede seguir activo con el contacto quitado y sin motivo antes de enviar una alerta (una centralita que no se duerme descarga la batería de 12 V). 0 = desactivado, máximo 240.",

  'xse': "Smart ED y Smart EQ (451 y 453).",
  'xse/canwrite':
      "Permitir escritura CAN y sondeo OBD. Algunas funciones dependen de esto.",
  'xse/rangeideal': "Autonomía ideal en km a plena carga, de 90 a 200.",
  'xse/soc_rsoc':
      "Mostrar el estado de carga real en lugar del valor que muestra el coche.",
  'xse/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xse/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xse/cell_interval_drv':
      "Intervalo en segundos de la supervisión de celdas durante la marcha. 0 = desactivado.",
  'xse/cell_interval_chg':
      "Intervalo en segundos de la supervisión de celdas durante la carga. 0 = desactivado.",
  'xse/cell_interval_awk':
      "Intervalo en segundos de la supervisión de celdas con el coche despierto. Por debajo de 30 segundos puede mantenerlo despierto.",
  'xse/lockstate':
      "Leer el estado del cierre. Solo necesario si el estado externo de puertas está cableado al puerto de expansión.",
  'xse/gpio_highlow':
      "Invertir la dirección EGPIO (de alto a bajo en vez de bajo a alto), para bloquear y desbloquear.",
  'xse/doorlock.port': "Puerto EGPIO que bloquea el coche.",
  'xse/doorunlock.port': "Puerto EGPIO que desbloquea el coche.",
  'xse/doorstatus.port': "Entrada EGPIO con el estado del cierre.",
  'xse/ignition.port': "Puerto EGPIO que activa el contacto.",
  'xse/egpio_timout': "Minutos que el contacto permanece activado.",
  'xse/preclimatime': "Duración de la climatización previa en minutos.",
  'xse/autosetrecu':
      "Activar la recirculación automáticamente. 0 = desactivado.",
  'xse/notify.trip':
      "Enviar una notificación con los valores del viaje al terminar de conducir.",
  'xse/reset.trip.charge':
      "Reiniciar los contadores de viaje al empezar a cargar en vez de al empezar a conducir.",
  'xse/reboot':
      "Minutos sin conexión al servidor V2 antes de reiniciar la red. 0 = desactivado.",
  'xse/doreboot':
      "Provoca un reinicio del módulo. El firmware lo restablece después.",

  'xsq': "smart EQ fortwo y forfour (453).",
  'xsq/canwrite':
      "Permitir escritura CAN en todo momento, necesaria para el sondeo OBD y la climatización previa.",
  'xsq/canwrite.caron': "Permitir escritura CAN solo con el coche encendido.",
  'xsq/canwrite.caroff': "Permitir escritura CAN solo con el coche apagado.",
  'xsq/canwrite.sleep': "Vaciar la lista de sondeo mientras el coche duerme.",
  'xsq/suffrange':
      "Notificar o detener la carga a esta autonomía en km. 0 = desactivado.",
  'xsq/suffsoc':
      "Notificar o detener la carga a este estado de carga en porcentaje. 0 = desactivado.",
  'xsq/full.km':
      "Autonomía en km a plena carga usada para la autonomía ideal, 126 WLTP o 155 NEDC.",
  'xsq/bcvalue': "Mostrar el valor de kWh por 100 km leído por OBD.",
  'xsq/resettrip':
      "Reiniciar los contadores de viaje al empezar a cargar en vez de al empezar a conducir.",
  'xsq/resettotal':
      "Reiniciar los kWh por 100 km calculados al encender el coche. Se desactiva tras el reinicio.",
  'xsq/reset.notify':
      "Enviar una notificación con los valores del viaje al reiniciar.",
  'xsq/extended.stats':
      "Mostrar estadísticas ampliadas con datos de mantenimiento y viaje. No recomendado para la app de iOS.",
  'xsq/12v.charge':
      "Recargar la batería de 12 V ante una alerta de baja tensión mediante la climatización previa.",
  'xsq/rebootnw':
      "Minutos sin conexión al servidor antes de reiniciar la red. 0 = desactivado.",
  'xsq/led':
      "LED de estado en EGPIO 7 a 9: rojo sin internet, azul con internet, verde V2 conectado.",
  'xsq/unlock.warning':
      "Avisar cuando el coche lleve diez minutos aparcado sin bloquear.",
  'xsq/door.warning':
      "Avisar cuando el coche lleve diez minutos aparcado con las puertas abiertas.",
  'xsq/park.timeout':
      "Segundos aparcado antes de comprobar los avisos de coche sin bloquear y puertas abiertas.",
  'xsq/indicator':
      "Hacer parpadear los intermitentes al bloquear y desbloquear a distancia. xsq preset elimina este ajuste y con ello lo desactiva.",
  'xsq/gps.log':
      "Enviar registros del historial GPS durante la marcha para rellenar los cortes de conexión.",
  'xsq/service.time':
      "Días hasta el próximo mantenimiento. -1 = desconocido, se lee del coche.",
  'xsq/calc.adcfactor':
      "Recalcular el factor ADC de 12 V una vez por carga CC/CC con la tensión leída por CAN.",
  'xsq/bms.alert.above.cycles':
      "Generar una alerta del BMS cuando el contactor de alta tensión haya conmutado este número de veces. Tras cada alerta el módulo sube el umbral por sí mismo.",
  'xsq/bms.contactor.1h.limit':
      "Ciclos máximos de los contactores por hora antes de generar una alerta.",
  'xsq/tpms.temp': "Mostrar las temperaturas de los neumáticos.",
  'xsq/tpms.alert.enable':
      "Generar alertas por presión de neumáticos baja y alta.",
  'xsq/tpms.front.pressure':
      "Presión objetivo de los neumáticos delanteros en kPa.",
  'xsq/tpms.rear.pressure':
      "Presión objetivo de los neumáticos traseros en kPa.",
  'xsq/tpms.value.warn':
      "Desviación en kPa respecto a la presión objetivo que genera un aviso.",
  'xsq/tpms.value.alert':
      "Desviación en kPa respecto a la presión objetivo que genera una alerta.",
  'xsq/obdii.743': "Sondear la ECU 743, p. ej. datos de mantenimiento.",
  'xsq/obdii.745': "Sondear la ECU 745, p. ej. el estado del cierre.",
  'xsq/obdii.745.tpms':
      "Sondear todos los datos TPMS (presión, temperatura, alerta). Desactivado = solo presión.",
  'xsq/obdii.79b':
      "Sondear la ECU 79b, p. ej. el estado de la batería de alta tensión.",
  'xsq/obdii.79b.cell':
      "Sondear el monitor de celdas del BMS (tensiones, temperaturas, resistencias).",
  'xsq/obdii.7e4':
      "Sondear la ECU 7e4, p. ej. si el cable de carga está conectado.",
  'xsq/obdii.7e4.dcdc': "Sondear los valores del convertidor CC/CC.",
  'xsq/cfg.preset.ver':
      "Estado: versión del preajuste de configuración aplicado por última vez, lo fija el módulo.",
  'xsq/12v.trickle.time':
      "Minutos que dura una carga de mantenimiento de 12 V. De 5 a 30.",
  'xsq/12v.trickle.park.days':
      "Días aparcado hasta una carga de mantenimiento de 12 V programada. 0 = desactivado.",
  'xsq/12v.trickle.park.time':
      "Hora local (HH:MM) de la carga de mantenimiento de 12 V programada.",
  'xsq/12v.trickle.park.duration':
      "Minutos que dura la carga de mantenimiento de 12 V programada. De 5 a 30.",
  'xsq/charge12v.threshold':
      "Entrada de la página de carga de mantenimiento: fija vehicle 12v.alert en 12v.ref menos esta tensión. Escrita sola no cambia nada.",
  'xsq/dcdc.log':
      "Enviar cada minuto durante la carga un registro del convertidor DC-DC como notificación de datos.",
  'xsq/calc.adcfactor.base':
      "Cuál de los factores ADC de 12 V calculados se aplica (índice; 2 = media recortada).",
  'xsq/canwrite.alert':
      "Bloquea todas las opciones de escritura CAN tras un salto inesperado de ciclos del contactor HV; el módulo la activa por sí mismo ante tal salto. Desactivada, libera el bloqueo.",
  'xsq/12v.trickle.charging':
      "Tensión de 12 V por debajo de la cual empieza una carga de mantenimiento.",

  'xtr': "Tesla Roadster.",
  'xtr/cooldown.current':
      "Corriente de carga en A durante el enfriado de la batería.",
  'xtr/cooldown.templimit':
      "Temperatura de batería en grados C a la que termina el enfriado.",
  'xtr/cooldown.timelimit': "Duración máxima del enfriado en minutos.",
  'xtr/digital.speedo': "Mostrar un velocímetro digital en el cuadro.",
  'xtr/digital.speedo.reps':
      "Número de repeticiones de cada trama del velocímetro digital.",
  'xtr/protect.lock':
      "Rechazar los comandos que puedan desbloquear el coche en marcha.",

  'xvu': "VW e-Up, Skoda Citigo-e iV y SEAT Mii electric.",
  'xvu/canwrite':
      "Permitir escritura CAN. El sondeo OBD y la climatización dependen de esto. Equivale a la función 15 de la app.",
  'xvu/modelyear':
      "Año del modelo. Define parámetros que difieren en coches anteriores a 2020, p. ej. la capacidad de batería.",
  'xvu/con_obd': "CAN1 está conectado al puerto OBD2.",
  'xvu/con_t26':
      "CAN3 está conectado al conector T26A bajo el asiento del acompañante.",
  'xvu/cc_onbat':
      "Permitir la climatización con la batería de tracción. Equivale a la función 22 de la app.",
  'xvu/cc_temp':
      "Temperatura interior objetivo en grados C para la climatización.",
  'xvu/chg_climit':
      "Límite de corriente de carga en A fijado en el coche. La instalación puede reducirlo más.",
  'xvu/chg_soclimit':
      "Límite de carga en porcentaje cuando no hay temporizador disponible.",
  'xvu/chg_autostop': "Detener la carga automáticamente al alcanzar el límite.",
  'xvu/chg_workaround':
      "Activar la solución para coches que abortan la carga tras despertar.",
  'xvu/ctp.maxpower':
      "Límite de potencia de carga en kW para estimar el tiempo hasta el final. 0 = sin límite.",
  'xvu/bat.soh.source':
      "Fuente del estado de salud: vw (valor oficial por OBD), charge (capacidad de carga) o range (estimación de autonomía).",
  'xvu/bms.autoreset':
      "Reiniciar las estadísticas de celdas automáticamente al empezar cada carga.",
  'xvu/cell_interval_drv':
      "Intervalo en segundos de la supervisión de celdas durante la marcha. 0 = desactivado.",
  'xvu/cell_interval_chg':
      "Intervalo en segundos de la supervisión de celdas durante la carga. 0 = desactivado.",
  'xvu/cell_interval_awk':
      "Intervalo en segundos de la supervisión de celdas con el coche despierto. Por debajo de 30 segundos puede mantenerlo despierto.",
  'xvu/dc_interval':
      "Intervalo en segundos del sondeo en carga CC. 0 = usar el intervalo de carga.",
  'xvu/notify.charge.start.delay':
      "Segundos tras iniciarse la carga antes de notificar, para conocer el tipo de carga.",
  'xvu/serv_warn_days': "Avisar estos días antes del próximo mantenimiento.",
  'xvu/serv_warn_range': "Avisar estos km antes del próximo mantenimiento.",
  'xvu/tpms_warn':
      "Desviación de presión de neumáticos en kPa que genera un aviso.",
  'xvu/tpms_alert':
      "Desviación de presión de neumáticos en kPa que genera una alerta.",
  'xvu/log.socmon.storetime':
      "Días que se conservan los registros del monitor de estado de carga. 0 = no registrar.",
  'xvu/log.chargecap.storetime':
      "Días que se conservan los registros de capacidad de carga. 0 = no registrar.",
  'xvu/log.chargecap.cpstep':
      "Paso en porcentaje de carga entre registros de capacidad de carga.",
  'xvu/log.chargecap.minvalid':
      "Tensión mínima de carga en V para que un registro de capacidad se considere válido.",

  'xte': "Plataforma Toyota e-TNGA: Toyota bZ4X y Subaru Solterra.",
  'xte/tpms.pressure.warn':
      "Presión de neumático en kPa por debajo de la cual se genera un aviso.",
  'xte/tpms.pressure.alert':
      "Presión de neumático en kPa por debajo de la cual se genera una alerta.",
  'xte/tpms.temp.warn':
      "Temperatura de neumático en grados C por encima de la cual se genera un aviso.",
  'xte/tpms.temp.alert':
      "Temperatura de neumático en grados C por encima de la cual se genera una alerta.",
  'xte/bat.nominal.ah':
      "Capacidad nominal de la batería en Ah para el estado de salud. 0 = automático, solo conocida para la batería de 96 celdas.",
  'xte/bat.nominal.volt':
      "Tensión nominal de la batería en V. 0 = automático, solo conocida para la batería de 96 celdas.",

  'xvc': "VW Crafter (desde 2017, motor de combustión).",
  'xvc/tank.capacity':
      "Capacidad del depósito en litros, para convertir el nivel de combustible en litros.",
  'xvc/probe.interval':
      "Segundos entre sondeos de control con el vehículo apagado. Valores menores descargan antes la batería de 12 V. 0 = desactivado.",
  'xvc/probe.idle':
      "Segundos entre sondeos de control una vez que el vehículo lleva probe.idle.after minutos apagado.",
  'xvc/probe.idle.after':
      "Minutos tras apagar hasta que el sondeo se ralentiza a probe.idle. 0 = no ralentizar nunca.",

  'xvg': "VW e-Golf.",

  'xji': "Jaguar I-Pace.",
};
