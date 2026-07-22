# Enterprise AI Security Gateway Demo

Demo reproducible para aplicar un baseline común de seguridad a modelos de Microsoft Foundry y Hugging Face desplegados en Azure Machine Learning.

Azure API Management actúa como AI gateway, Azure AI Content Safety inspecciona prompts y respuestas, Defender for AI aporta detecciones nativas y Microsoft Sentinel convierte bloqueos repetidos del gateway en incidentes SOC.

```mermaid
flowchart LR
    Client[Client] --> APIM[Azure API Management]
    APIM --> CS[Azure AI Content Safety]
    APIM --> Foundry[Microsoft Foundry]
    APIM --> AML[Azure ML + Hugging Face]
    APIM --> Logs[Log Analytics]
    Logs --> Sentinel[Microsoft Sentinel]
    Sentinel --> Defender[Microsoft Defender portal]
    Foundry --> DefenderAI[Defender for AI]
    DefenderAI --> Defender
```

## Qué demuestra

- Un contrato OpenAI-compatible para dos plataformas de inferencia.
- Prompt Shields y categorías de daño aplicadas centralmente desde APIM.
- Autenticación entre servicios mediante managed identity.
- Moderación de prompts y respuestas.
- Logs APIM en tablas resource-specific.
- Detección Sentinel con umbral anti-ruido.
- Diferencias entre Content Safety, Defender for AI y Defender for APIs.
- Diagnóstico de falsos positivos y caracteres Unicode invisibles.

## Quick start

> Este laboratorio crea recursos facturables. Revisa costes, permisos y cuotas antes de desplegarlo.

```bash
git clone https://github.com/josemzr/enterprise-ai-security-gateway-demo.git
cd enterprise-ai-security-gateway-demo
cp .env.example .env
```

Completa en `.env`:

```dotenv
AZURE_SUBSCRIPTION_ID=<subscription-id>
AZURE_APIM_PUBLISHER_EMAIL=<security-team@example.com>
```

Despliega y valida:

```bash
az login
scripts/setup-demo.sh
scripts/run-demo.sh all
```

Genera tráfico para comprobar la detección de Sentinel:

```bash
scripts/generate-sentinel-traffic.sh
scripts/show-apim-security-events.sh
```

## Documentación

La guía completa incluye prerrequisitos, despliegue paso a paso, arquitectura, troubleshooting, costes, falsos positivos y limpieza:

**[Abrir la guía de la demo](docs/GUIA-DEMO.md)**

## Limpieza

Para detener el compute continuo del endpoint de Azure ML:

```bash
scripts/cleanup-demo.sh
```

## Alcance

El proyecto está diseñado para demostración y laboratorio. APIM Developer, endpoints públicos y los valores predeterminados no constituyen una arquitectura de producción. Para producción deben añadirse private endpoints, autenticación del consumidor, restricciones de red, rate limits, alta disponibilidad y gobierno de cambios.
