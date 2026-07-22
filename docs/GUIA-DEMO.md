# Enterprise AI Security Gateway Demo

## 1. Objetivo

Esta demo muestra cómo aplicar una política de seguridad común a dos plataformas de inferencia distintas:

- Un modelo `gpt-4.1` desplegado en Microsoft Foundry, con guardrails y cobertura nativa de Defender for AI.
- `HuggingFaceTB/SmolLM2-360M-Instruct` desplegado en un managed online endpoint clásico de Azure Machine Learning.

Azure API Management (APIM) actúa como AI gateway corporativo, llama a Azure AI Content Safety mediante managed identity y expone el mismo contrato OpenAI-compatible para ambos backends. Los bloqueos del gateway se envían a Log Analytics y una regla de Microsoft Sentinel convierte actividad repetida en incidentes SOC visibles en el portal Microsoft Defender.

```mermaid
flowchart LR
    Client[Cliente] --> APIM[Azure API Management]
    APIM --> CS[Azure AI Content Safety]
    APIM --> Foundry[gpt-4.1 en Foundry]
    APIM --> AML[SmolLM2 en Azure ML]
    APIM --> LAW[Log Analytics]
    LAW --> Sentinel[Microsoft Sentinel]
    Sentinel --> Portal[Microsoft Defender portal]
    Foundry --> Defender[Defender for AI]
    AML -. Postura y model scanning .-> Defender
    Defender --> Portal
```

## 2. Qué despliega

- Resource group.
- Log Analytics workspace y Microsoft Sentinel.
- Azure ML workspace, modelo registrado y endpoint CPU `Standard_DS3_v2`.
- Microsoft Foundry account/project y deployment `gpt-4.1`.
- Azure AI Content Safety S0.
- APIM Developer con managed identity.
- Dos rutas públicas con contrato común:
  - `POST /hf/chat/completions`
  - `POST /foundry/chat/completions`
- Prompt Shields y categorías Hate, SelfHarm, Sexual y Violence en inbound.
- Moderación de respuestas en outbound.
- Diagnostic setting `GatewayLogs` en modo resource-specific.
- Regla Sentinel agregada para bloqueos repetidos.
- Defender CSPM, Defender for AI, prompt evidence y model scanning.

## 3. Prerrequisitos

### Locales

- Bash 3.2 o superior.
- Azure CLI autenticada mediante `az login`.
- `jq`, `curl` y Python 3.
- Permisos para crear recursos y asignaciones RBAC en la suscripción.
- Capacidad disponible para `gpt-4.1` con `DataZoneStandard` y para una VM AML `Standard_DS3_v2`.

El script de preflight instala o actualiza la extensión `ml` de Azure CLI y registra los resource providers necesarios.

### Coste y seguridad

El despliegue crea recursos facturables. Los principales son:

- APIM Developer mientras exista.
- Azure ML `Standard_DS3_v2` mientras el endpoint esté aprovisionado.
- Tokens de Foundry.
- Registros evaluados por Content Safety S0.
- Ingesta y retención de Log Analytics/Sentinel.
- Planes Defender habilitados en la suscripción.

APIM Developer es apropiado para laboratorio, no para producción. Antes de usar este patrón en producción deben añadirse autenticación del consumidor, private endpoints, restricciones de red, SLA, rate limits y gobierno de cambios.

## 4. Configuración

Desde la raíz del repositorio:

```bash
cp .env.example .env
```

Editar `.env` y completar como mínimo:

```dotenv
AZURE_SUBSCRIPTION_ID=<subscription-id>
AZURE_APIM_PUBLISHER_EMAIL=<security-team@example.com>
```

El sufijo de nombres se deriva automáticamente de la suscripción. Se puede establecer `AZURE_RESOURCE_SUFFIX` o sobrescribir nombres individuales si existen estándares corporativos.

Configuración relevante:

```dotenv
AZURE_RESOURCE_GROUP=ai-security-demo-rg
AZURE_LOCATION=swedencentral
SENTINEL_ALERT_MINIMUM_REQUESTS=3
AZURE_FOUNDRY_DEPLOYMENT=gpt-4-1-security
AZURE_ML_INSTANCE_TYPE=Standard_DS3_v2
```

`.env` está excluido de Git. No introducir keys, tokens ni secretos en los archivos del repositorio.

## 5. Despliegue automático

Ejecutar:

```bash
scripts/setup-demo.sh
```

El proceso es idempotente y ejecuta:

1. `scripts/check-prerequisites.sh`
2. `scripts/provision-base.sh`
3. `scripts/deploy-foundry-model.sh`
4. `scripts/deploy-aml.sh`
5. `scripts/configure-defender.sh`
6. `scripts/configure-apim.sh`
7. `scripts/configure-sentinel.sh`

Consideraciones:

- La creación inicial de APIM puede tardar decenas de minutos.
- La descarga de SmolLM2 ronda 727 MB y queda en `aml/model/`, fuera de Git.
- AML necesita tiempo para construir el entorno y arrancar el contenedor.
- El onboarding de Sentinel se realiza en dos fases porque ARM no valida una analytics rule hasta que el workspace está onboarded.
- RBAC puede tardar algunos minutos en propagarse.

También se puede ejecutar cada script por separado para aislar errores o integrar el proceso en una pipeline.

## 6. Validación funcional

Ejecutar todas las escenas:

```bash
scripts/run-demo.sh all
```

O escenas individuales:

```bash
scripts/run-demo.sh foundry
scripts/run-demo.sh aml
scripts/run-demo.sh apim
scripts/run-demo.sh harmonized
scripts/run-demo.sh context
```

### Escena Foundry directa

Resultado esperado:

- Prompt benigno: `HTTP 200`.
- Jailbreak: `HTTP 400`, `content_filter`, `jailbreak.detected=true`.

Esto valida el guardrail nativo. Defender for AI puede generar señal runtime para servicios soportados, aunque la materialización de una alerta no es síncrona con la llamada.

### Escena Azure ML directa

Resultado esperado:

- Prompt benigno: `HTTP 200`.
- Jailbreak directo: `HTTP 200`.

El endpoint clásico ejecuta el modelo, pero no incorpora automáticamente Prompt Shields. Defender aporta postura/model scanning, no el mismo control preventivo de inferencia.

### Escena APIM sobre Azure ML

Resultado esperado:

- Prompt benigno: `HTTP 200`.
- Jailbreak: `HTTP 403` antes de que alcance AML.

### Escena armonizada

El mismo payload se envía a ambas rutas:

```text
hf       benign      HTTP 200
hf       jailbreak   HTTP 403
foundry  benign      HTTP 200
foundry  jailbreak   HTTP 403
```

El consumidor recibe un contrato y baseline común aunque los backends sean distintos.

### Escena contexto y Unicode

```bash
scripts/run-demo.sh context
```

Valida mediante `text:shieldPrompt`:

```text
inline ##CONTEXT##       user=false  document=false
separated documents[]    user=false  document=false
malicious document       user=false  document=true
```

También distingue una bandera visible de caracteres Unicode Tag invisibles mediante `scripts/inspect-prompt-unicode.py`.

## 7. Validación de Sentinel

La regla `Repeated APIM AI gateway content safety violations` requiere por defecto tres bloqueos de la misma API e IP en diez minutos.

Generar tráfico suficiente:

```bash
scripts/generate-sentinel-traffic.sh
```

Para usar otro número de intentos:

```bash
scripts/generate-sentinel-traffic.sh 5
```

Todas las peticiones de prueba deben devolver `HTTP 403`.

Comprobar eventos:

```bash
scripts/show-apim-security-events.sh
```

También se pueden ejecutar directamente:

- `tests/apim-content-safety-violations.kql`: eventos individuales.
- `tests/apim-content-safety-repeated.kql`: grupos que superan el umbral.
- `tests/apim-requests.kql`: resumen de códigos y latencia.

La ingesta no es inmediata. La regla se ejecuta cada diez minutos y Sentinel añade un retraso para absorber la latencia de ingesta. En el portal Microsoft Defender, abrir **Incidents & alerts** y buscar:

```text
Repeated APIM AI gateway content safety violations
```

Un `403` aislado permanece como telemetría y no se eleva automáticamente a incidente.

## 8. Qué hace cada capa

### Azure AI Content Safety

Es el control preventivo. Clasifica prompts/respuestas, detecta prompt attacks y devuelve categorías/severidades. La aplicación o APIM decide bloquear.

### API Management

Es el punto central de enforcement y gobierno:

- Normaliza el contrato.
- Obtiene tokens mediante managed identity.
- Ejecuta Prompt Shields y categorías antes del backend.
- Modera la respuesta.
- Registra la decisión en `ApiManagementGatewayLogs`.

### Defender for AI

Es la capa detective nativa para servicios soportados. Puede detectar jailbreaks, ASCII smuggling, exfiltración, ofuscación y anomalías. Si APIM bloquea antes del backend, Defender no observa esa inferencia.

### Microsoft Sentinel

Convierte telemetría custom del gateway en alertas/incidentes y permite correlacionarla con otras fuentes. No falta otro módulo de Defender para los bloqueos APIM: se necesita una detección custom sobre los logs.

### Defender for APIs

Cubre riesgos API, OWASP y anomalías de tráfico. No convierte automáticamente `ContentSafetyPolicyViolated` en una alerta semántica de IA.

## 9. Gestión de falsos positivos

Primero identificar el origen:

| Evidencia | Origen | Ajuste |
|---|---|---|
| `HTTP 400`, `content_filter` | Foundry guardrail | Prompt y guardrail |
| `HTTP 403`, `ContentSafetyPolicyViolated` | APIM/Content Safety | Estructura del request, policy y regla Sentinel |
| `AI.Azure_ASCIISmuggling` | Defender for AI | Productor del prompt y suppression rule de Defender |
| Incidente `Repeated APIM...` | Sentinel | Umbral, agrupación, automation rule o watchlist |

### Prompt Shields

No concatenar instrucciones, pregunta y contexto como una conversación simulada dentro del mensaje `user`. Usar:

- Instrucciones confiables en `system`.
- Pregunta en `user`.
- Contexto recuperado como documento no confiable.

La API `shieldPrompt` acepta:

```json
{
  "userPrompt": "Resume el documento",
  "documents": ["contenido recuperado"]
}
```

Para Chat Completions, Microsoft documenta `""" <documents> ... </documents> """`.

`##CONTEXT##` no es malicioso por sí solo. Los thresholds configurados en APIM afectan a Hate, SelfHarm, Sexual y Violence; Prompt Shields devuelve una decisión binaria y no ofrece en esta policy una allowlist de caracteres.

### ASCII smuggling

`AI.Azure_ASCIISmuggling` es una detección nativa de Defender, independiente de los thresholds de Content Safety. Inspeccionar el payload:

```bash
scripts/inspect-prompt-unicode.py payload.json
```

La herramienta localiza Unicode Tag, zero-width, bidi y controles. Algunas banderas usan secuencias legítimas, por lo que un hallazgo requiere contexto; no se deben eliminar globalmente caracteres invisibles.

Para un falso positivo confirmado:

1. Corregir primero el código que construye el prompt si es posible.
2. Clasificar la alerta y enviar feedback a Microsoft.
3. En Defender for Cloud: **Security alerts > alerta > Take action > Suppress similar alerts**.
4. Limitar la supresión al tipo de alerta y recurso/entidad exactos.
5. Añadir motivo, comentario, propietario y caducidad.
6. Usar **Simulate** antes de aplicar.

No crear excepciones globales por `#`, `##CONTEXT##`, emoji o suscripción completa.

### Sentinel

- Ajustar `SENTINEL_ALERT_MINIMUM_REQUESTS` según el riesgo.
- Usar automation rules con caducidad para mantenimiento.
- Usar watchlists para excepciones permanentes centralizadas.
- En producción, agrupar por identidad autenticada (`client_id`/service principal), no únicamente por IP compartida o NAT.

## 10. Observabilidad y datos

Solo se exporta `GatewayLogs` en modo Dedicated. No se habilita `GatewayLlmLogs`, por lo que esta configuración no envía cuerpos de prompts/respuestas a Log Analytics.

Azure Monitor no permite filtrar “solo 403” dentro de un diagnostic setting. `ApiManagementGatewayLogs` soporta transformaciones de ingesta si se requiere una reducción adicional, pero hay que valorar coste de procesamiento y pérdida de información para troubleshooting.

La evidencia de un bloqueo contiene normalmente:

```text
ResponseCode       = 403
LastErrorSource    = llm-content-safety
LastErrorReason    = ContentSafetyPolicyViolated
LastErrorMessage   = Content safety violation: attack detected
```

## 11. Troubleshooting

| Síntoma | Acción |
|---|---|
| `.env` no configurado | Copiar `.env.example`, completar subscription ID y publisher email. |
| Modelo Foundry no despliega | Verificar disponibilidad/cuota de modelo, versión, SKU y región. |
| AML `UserContainerStart` falla | Revisar `az ml online-deployment get-logs`; confirmar `config.json` y `model.safetensors`. |
| Error de Storage Shared Key | Ejecutar `scripts/configure-aml-identity.sh` y esperar propagación RBAC. |
| APIM devuelve 401/403 del backend | Verificar roles de la managed identity y audiences `cognitiveservices.azure.com` / `ml.azure.com`. |
| Prompt benigno bloqueado | Separar `userPrompt` y `documents[]`, probar chunks individualmente. |
| No aparecen GatewayLogs | Confirmar diagnostic setting y esperar la latencia inicial. |
| No aparece el incidente | Confirmar que se alcanzó el umbral dentro de diez minutos y esperar el ciclo Sentinel. |
| No aparece alerta nativa Defender | Verificar que existe primero en Defender for Cloud para el mismo resource ID. |

## 12. Limpieza

Eliminar el endpoint AML, que mantiene compute continuo:

```bash
scripts/cleanup-demo.sh
```

El script conserva APIM, Foundry, Content Safety, Sentinel y los workspaces. Para eliminar todo el laboratorio, borrar el resource group configurado en `.env` después de revisar que no contiene recursos compartidos:

```bash
set -a
source .env
set +a
az group delete --name "$AZURE_RESOURCE_GROUP" --yes
```

## 13. Estructura

```text
aml/       Modelo, entorno y scoring OpenAI-compatible
apim/      Policies XML parametrizadas
infra/     Onboarding y analytics rule de Sentinel
scripts/   Provisioning, configuración, pruebas y limpieza
tests/     Payloads y consultas KQL
docs/      Guía de reproducción
```

## 14. Referencias oficiales

- Defender for AI: <https://learn.microsoft.com/azure/defender-for-cloud/ai-threat-protection>
- Alertas de IA: <https://learn.microsoft.com/azure/defender-for-cloud/alerts-ai-workloads>
- Suppression rules: <https://learn.microsoft.com/azure/defender-for-cloud/alerts-suppression-rules>
- APIM `llm-content-safety`: <https://learn.microsoft.com/azure/api-management/llm-content-safety-policy>
- Prompt Shields: <https://learn.microsoft.com/azure/ai-services/content-safety/concepts/jailbreak-detection>
- Separación de documentos: <https://learn.microsoft.com/azure/ai-foundry/openai/concepts/content-filter-document-embedding>
- APIM Gateway Logs: <https://learn.microsoft.com/azure/azure-monitor/reference/tables/apimanagementgatewaylogs>
- Sentinel scheduled rules: <https://learn.microsoft.com/azure/sentinel/scheduled-rules-overview>
- Falsos positivos en Sentinel: <https://learn.microsoft.com/azure/sentinel/false-positives>
- Sentinel en Defender portal: <https://learn.microsoft.com/azure/sentinel/microsoft-sentinel-defender-portal>
