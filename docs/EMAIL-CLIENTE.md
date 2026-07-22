Asunto: Material y próximos pasos - Seguridad de IA con Defender, APIM, Content Safety y Sentinel

Hola equipo,

Gracias por la sesión de hoy. Os comparto el repositorio con la demo completa y sanitizada para que podáis reproducirla en vuestra propia suscripción:

https://github.com/josemzr/enterprise-ai-security-gateway-demo

La guía paso a paso está en `docs/GUIA-DEMO.md`. La configuración se realiza desde `.env.example`; no hay nombres, IDs ni credenciales del entorno utilizado durante la sesión.

Como resumen de lo que revisamos:

- APIM puede actuar como AI gateway común para modelos nativos de Foundry y para modelos externos desplegados en Azure Machine Learning.
- Azure AI Content Safety aplica controles preventivos antes y después de la inferencia. APIM utiliza managed identity para llamar a Content Safety y a los backends, sin almacenar keys.
- Defender for AI genera detecciones nativas cuando la inferencia alcanza un servicio soportado. Si APIM bloquea una petición antes del backend, Defender no observa esa inferencia.
- Los bloqueos de APIM se envían a `ApiManagementGatewayLogs`. Microsoft Sentinel utiliza una regla custom para convertir actividad repetida en alertas e incidentes visibles en el portal Microsoft Defender.
- No falta un módulo adicional de Defender para este caso: la integración APIM -> Log Analytics -> Sentinel es una configuración de observabilidad y detección del gateway.
- La regla de ejemplo evita generar un incidente por cada bloqueo aislado. Por defecto requiere tres bloqueos de la misma API e IP en diez minutos; el umbral es configurable.
- Para reducir ingesta, la demo exporta únicamente `GatewayLogs`, no cuerpos de prompts/respuestas ni métricas de plataforma.

Sobre los falsos positivos:

- La prueba con Azure AI Content Safety confirmó que `##CONTEXT##` no se clasifica como ataque por sí solo.
- Las alertas `AI.Azure_ASCIISmuggling` son detecciones nativas de Defender y son independientes de los thresholds Hate/Violence/Sexual/SelfHarm de Content Safety.
- Algunas banderas y emojis pueden contener secuencias Unicode especiales. El repositorio incluye una herramienta que muestra los code points invisibles para diferenciar contenido legítimo de una posible técnica de smuggling.
- Antes de crear una supresión, recomendamos identificar la capa que originó la alerta, revisar el código que construye el prompt y separar instrucciones, pregunta y documentos.
- Si el falso positivo queda confirmado, la suppression rule debe limitarse al tipo de alerta y recurso/entidad afectados, incluir caducidad y probarse con `Simulate`. No conviene excluir globalmente almohadillas, emojis o caracteres Unicode.

El repositorio incluye scripts para:

1. Comprobar prerrequisitos.
2. Desplegar los recursos de forma idempotente.
3. Ejecutar las escenas de Foundry, Azure ML y APIM.
4. Probar separación de documentos y Unicode invisible.
5. Generar tráfico suficiente para validar el incidente Sentinel.
6. Eliminar el endpoint AML para detener su coste de compute.

Como próximos pasos propondría:

- Reproducir la demo en una suscripción de laboratorio.
- Revisar con los desarrolladores del agente cómo se construyen los mensajes y el contexto.
- Analizar uno de los payloads que originó `AI.Azure_ASCIISmuggling`, conservando roles y code points pero retirando datos sensibles.
- Definir umbrales y excepciones según identidad autenticada (`client_id` o service principal), no solo por IP.
- Acordar retención, volumen de logs, private endpoints y autenticación del frontend antes de llevar el patrón a producción.

Un saludo,
Jose
