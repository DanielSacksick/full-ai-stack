from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import StreamingResponse, JSONResponse
import json
from datetime import datetime, timezone
from typing import Union # For type hinting

from app.models import (
    OllamaGenerationRequest,
    OllamaGenerationResponse,
    OllamaStreamResponse,
    OllamaMessage # Used in OllamaStreamResponse for chat
)
from app.config import settings
from app.providers import BaseProvider, OpenAIProvider
# Import other providers when they are ready
# from app.providers.anthropic_provider import AnthropicProvider
# from app.providers.mistral_provider import MistralProvider
# from app.providers.groq_provider import GroqProvider

app = FastAPI(
    title="Ollama Cloud Proxy",
    description="A proxy that routes Ollama-style requests to various cloud LLM providers.",
    version="0.1.0"
)

# --- Provider Instantiation ---
# Providers are initialized here. They will only be functional if their respective API keys are set in the environment/.env file.
# A dictionary to hold available providers. Keys could be simple names like "openai", "anthropic".
AVAILABLE_PROVIDERS: dict[str, BaseProvider] = {}

if settings.openai_api_key:
    try:
        AVAILABLE_PROVIDERS["openai"] = OpenAIProvider(api_key=settings.openai_api_key)
        print("OpenAI Provider initialized.")
    except ValueError as e:
        print(f"Warning: OpenAI Provider could not be initialized: {e}")
else:
    print("Warning: OPENAI_API_KEY not found. OpenAI provider will not be available.")

# --- TODO: Instantiate other providers similarly ---
# if settings.anthropic_api_key:
#     try:
#         AVAILABLE_PROVIDERS["anthropic"] = AnthropicProvider(api_key=settings.anthropic_api_key)
#         print("Anthropic Provider initialized.")
#     except ValueError as e:
#         print(f"Warning: Anthropic Provider could not be initialized: {e}")
# else:
#     print("Warning: ANTHROPIC_API_KEY not found. Anthropic provider will not be available.")

# if settings.mistral_api_key:
#     try:
#         AVAILABLE_PROVIDERS["mistral"] = MistralProvider(api_key=settings.mistral_api_key)
#         print("Mistral Provider initialized.")
#     except ValueError as e:
#         print(f"Warning: Mistral Provider could not be initialized: {e}")
# else:
#     print("Warning: MISTRAL_API_KEY not found. Mistral provider will not be available.")

# if settings.groq_api_key:
#     try:
#         AVAILABLE_PROVIDERS["groq"] = GroqProvider(api_key=settings.groq_api_key)
#         print("Groq Provider initialized.")
#     except ValueError as e:
#         print(f"Warning: Groq Provider could not be initialized: {e}")
# else:
#     print("Warning: GROQ_API_KEY not found. Groq provider will not be available.")


def get_provider(requested_model_name: str) -> BaseProvider | None:
    """
    Determines the appropriate provider based on the requested model name and model_mapping.
    """
    normalized_ollama_model_name = requested_model_name.lower()
    
    # Check if the requested model is directly mapped in settings.model_mapping
    # The value from model_mapping is the actual provider-specific model string.
    provider_specific_model_name = settings.model_mapping.get(normalized_ollama_model_name, normalized_ollama_model_name)

    # Simple routing logic. This can be made more sophisticated.
    # It checks prefixes of the *provider-specific model name* or common aliases.
    # This assumes that model_mapping.json correctly maps an Ollama alias to a provider model string
    # that helps identify the provider.
    
    # Example: Ollama model "my-gpt4" maps to "gpt-4-turbo" via settings.model_mapping.
    # The "gpt-" prefix in "gpt-4-turbo" routes to OpenAI.

    if "openai" in AVAILABLE_PROVIDERS:
        # Check common OpenAI model prefixes or if the alias itself suggests OpenAI
        if provider_specific_model_name.startswith(("gpt-", "text-")) or \
           normalized_ollama_model_name.startswith("openai") or \
           normalized_ollama_model_name in ["gpt4", "gpt-4", "gpt3.5", "gpt-3.5-turbo"]:
            return AVAILABLE_PROVIDERS["openai"]

    # --- TODO: Add routing logic for other providers ---
    # if "anthropic" in AVAILABLE_PROVIDERS:
    #     if provider_specific_model_name.startswith("claude-") or \
    #        normalized_ollama_model_name.startswith("anthropic") or \
    #        normalized_ollama_model_name.startswith("claude"):
    #         return AVAILABLE_PROVIDERS["anthropic"]

    # if "mistral" in AVAILABLE_PROVIDERS:
    #     if provider_specific_model_name.startswith(("mistral-", "mixtral-")) or \
    #        normalized_ollama_model_name.startswith("mistral") or \
    #        normalized_ollama_model_name.startswith("mixtral"):
    #         return AVAILABLE_PROVIDERS["mistral"]
            
    # if "groq" in AVAILABLE_PROVIDERS:
    #     # Groq uses specific model IDs like 'llama3-8b-8192'
    #     # We can check if 'groq' is in the alias or if the provider_specific_model_name matches known Groq patterns
    #     if "groq" in normalized_ollama_model_name or \
    #        provider_specific_model_name.startswith(("llama3-", "mixtral-8x7b", "gemma-")): # Groq model IDs often have these patterns
    #         return AVAILABLE_PROVIDERS["groq"]

    print(f"No provider found for model: {requested_model_name} (mapped to: {provider_specific_model_name})")
    return None


async def ollama_stream_generator(provider_stream_method, requested_model_name: str, is_chat_style: bool):
    """
    Wraps the provider's streaming generator to output Ollama-compatible JSON lines.
    """
    try:
        async for chunk in provider_stream_method:
            # The provider's stream method should yield OllamaStreamResponse objects
            yield json.dumps(chunk.model_dump(exclude_none=True)) + "\\n"
    except Exception as e:
        print(f"Error during stream generation for model {requested_model_name}: {e}")
        # Yield a final error message in Ollama stream format
        error_content_key = "message" if is_chat_style else "response"
        error_obj_content = OllamaMessage(role="assistant", content=f"Proxy Error: {str(e)}") if is_chat_style else f"Proxy Error: {str(e)}"
        
        error_response_dict = {
            "model": requested_model_name,
            "created_at": datetime.now(timezone.utc).isoformat(),
            error_content_key: error_obj_content,
            "done": True
        }
        # Manually construct the JSON string for the error to ensure correct format
        if is_chat_style:
             error_response_dict["message"] = error_response_dict["message"].model_dump(exclude_none=True)

        yield json.dumps(error_response_dict) + "\\n"


@app.post("/api/generate", response_model=None) # response_model=None for StreamingResponse
async def api_generate(request_data: OllamaGenerationRequest, raw_request: Request):
    """
    Handles Ollama /api/generate requests.
    This endpoint is typically used for prompt-based generation.
    """
    if not request_data.prompt and not request_data.messages:
        # Ollama's /api/generate usually expects a "prompt".
        # If "messages" are provided, it might be an attempt to use /api/chat through this endpoint.
        # We'll prioritize "prompt" for /api/generate if available.
        # If only "messages" are present, we might adapt, but strictly /api/generate uses "prompt".
         raise HTTPException(status_code=400, detail="Missing 'prompt' for /api/generate. For chat-like interactions, use /api/chat or ensure your client sends a 'prompt'.")

    provider = get_provider(request_data.model)
    if not provider:
        raise HTTPException(status_code=400, detail=f"Unsupported model or provider not available: {request_data.model}")

    # Log the request
    # print(f"Received /api/generate request for model {request_data.model}, stream: {request_data.stream}")
    # print(f"Payload: {request_data.model_dump_json(indent=2)}")


    if request_data.stream:
        return StreamingResponse(
            ollama_stream_generator(provider.generate_stream(request_data), request_data.model, is_chat_style=False),
            media_type="application/x-ndjson" # Ollama uses this for streaming
        )
    else:
        response_data: OllamaGenerationResponse = await provider.generate_non_stream(request_data)
        return JSONResponse(content=response_data.model_dump(exclude_none=True))


@app.post("/api/chat", response_model=None) # response_model=None for StreamingResponse
async def api_chat(request_data: OllamaGenerationRequest, raw_request: Request):
    """
    Handles Ollama /api/chat requests.
    This endpoint is used for message-based (conversational) generation.
    """
    if not request_data.messages:
        raise HTTPException(status_code=400, detail="Missing 'messages' array for /api/chat.")

    provider = get_provider(request_data.model)
    if not provider:
        raise HTTPException(status_code=400, detail=f"Unsupported model or provider not available: {request_data.model}")

    # Log the request
    # print(f"Received /api/chat request for model {request_data.model}, stream: {request_data.stream}")
    # print(f"Payload: {request_data.model_dump_json(indent=2)}")

    if request_data.stream:
        return StreamingResponse(
            ollama_stream_generator(provider.generate_stream(request_data), request_data.model, is_chat_style=True),
            media_type="application/x-ndjson"
        )
    else:
        response_data: OllamaGenerationResponse = await provider.generate_non_stream(request_data)
        return JSONResponse(content=response_data.model_dump(exclude_none=True))


# Basic root endpoint for health check or info
@app.get("/")
async def root():
    return {
        "message": "Ollama Cloud Proxy is running.",
        "available_providers": list(AVAILABLE_PROVIDERS.keys()),
        "model_mapping": settings.model_mapping
    }

if __name__ == "__main__":
    import uvicorn
    # It's common to run FastAPI with Uvicorn from the command line,
    # but this allows direct execution for simple testing.
    # Port 11435 to avoid conflict if a real Ollama is on 11434.
    # Your OpenWebUI should be configured to point to this proxy's address and port.
    uvicorn.run(app, host="0.0.0.0", port=11435)
