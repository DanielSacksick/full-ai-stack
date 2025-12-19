import httpx
import json
import time
from datetime import datetime, timezone
from typing import AsyncGenerator, List, Dict, Any, Optional

from app.models import (
    OllamaGenerationRequest,
    OllamaGenerationResponse,
    OllamaStreamResponse,
    OllamaMessage,
    OllamaGenerationResponseContent
)
from .base_provider import BaseProvider
from app.config import settings # To access API keys and model_mapping

class OpenAIProvider(BaseProvider):
    def __init__(self, api_key: str, base_url: Optional[str] = "https://api.openai.com/v1"):
        super().__init__(api_key, base_url)
        # Ensure headers are correctly typed for httpx
        headers: Dict[str, str] = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json"
        }
        self.client = httpx.AsyncClient(base_url=self.base_url, headers=headers, timeout=60.0)

    # This uses the helper from BaseProvider, passing the global settings.model_mapping
    def get_openai_model_name(self, ollama_model_name: str) -> str:
        return self._get_model_name(ollama_model_name, settings.model_mapping)

    async def generate_stream(self, request: OllamaGenerationRequest) -> AsyncGenerator[OllamaStreamResponse, None]:
        openai_model = self.get_openai_model_name(request.model)
        
        payload: Dict[str, Any] = {
            "model": openai_model,
            "stream": True,
        }

        if request.messages:
            payload["messages"] = self._convert_ollama_messages_to_provider_format(request.messages)
        elif request.prompt:
            # OpenAI's chat completions endpoint expects a 'messages' array.
            payload["messages"] = [{"role": "user", "content": request.prompt}]
        else:
            # Should be caught by Pydantic, but as a safeguard:
            error_response = OllamaStreamResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response="Error: Prompt or messages are required.",
                done=True
            )
            yield error_response
            return

        if request.format == "json":
            payload["response_format"] = {"type": "json_object"}
        
        if request.options:
            if "temperature" in request.options: payload["temperature"] = request.options["temperature"]
            if "top_p" in request.options: payload["top_p"] = request.options["top_p"]
            if "max_tokens" in request.options: payload["max_tokens"] = request.options["max_tokens"]
            # Add other OpenAI-specific option mappings here (e.g., presence_penalty, frequency_penalty)

        endpoint = "/chat/completions"
        
        try:
            async with self.client.stream("POST", endpoint, json=payload) as response:
                if response.status_code != 200:
                    error_content = await response.aread()
                    yield OllamaStreamResponse(
                        model=request.model,
                        created_at=datetime.now(timezone.utc).isoformat(),
                        response=f"Error from OpenAI: {response.status_code} - {error_content.decode()}",
                        done=True
                    )
                    return

                # accumulated_content = "" # For reconstructing full message if needed for final 'done' message
                async for line in response.aiter_lines():
                    if line.strip():
                        if line == 'data: [DONE]':
                            # Send a final "done" message.
                            # Ollama's own stream often sends the last chunk with done=false, then a done=true with no content.
                            # For simplicity here, the last content chunk will have done=False.
                            # The [DONE] signal means we send a final marker.
                            final_done_response = OllamaStreamResponse(
                                model=request.model,
                                created_at=datetime.now(timezone.utc).isoformat(),
                                response="", # No new content for the final done message typically
                                message=OllamaMessage(role="assistant", content="") if request.messages else None,
                                done=True
                            )
                            yield final_done_response
                            break
                        
                        if line.startswith('data: '):
                            try:
                                data_json = json.loads(line[len('data: '):])
                                if data_json.get('choices') and len(data_json['choices']) > 0:
                                    delta = data_json['choices'][0].get('delta', {})
                                    content_chunk = delta.get('content', '')
                                    
                                    if content_chunk is not None: # Ensure content_chunk is not None (can be empty string)
                                        # accumulated_content += content_chunk
                                        
                                        # Adapt to Ollama's /api/generate vs /api/chat stream format
                                        if request.prompt and not request.messages: # Likely /api/generate
                                            chunk_response = OllamaStreamResponse(
                                                model=request.model,
                                                created_at=datetime.now(timezone.utc).isoformat(),
                                                response=content_chunk,
                                                done=False
                                            )
                                        else: # Likely /api/chat
                                            chunk_response = OllamaStreamResponse(
                                                model=request.model,
                                                created_at=datetime.now(timezone.utc).isoformat(),
                                                message=OllamaMessage(role="assistant", content=content_chunk),
                                                done=False
                                            )
                                        yield chunk_response
                            except json.JSONDecodeError:
                                print(f"Error decoding JSON from OpenAI stream: {line}")
        except httpx.RequestError as e:
            yield OllamaStreamResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response=f"HTTPX RequestError connecting to OpenAI: {str(e)}",
                done=True
            )
        except Exception as e_gen:
             yield OllamaStreamResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response=f"Generic error during OpenAI stream: {str(e_gen)}",
                done=True
            )


    async def generate_non_stream(self, request: OllamaGenerationRequest) -> OllamaGenerationResponse:
        openai_model = self.get_openai_model_name(request.model)
        payload: Dict[str, Any] = {
            "model": openai_model,
            "stream": False,
        }

        if request.messages:
            payload["messages"] = self._convert_ollama_messages_to_provider_format(request.messages)
        elif request.prompt:
            payload["messages"] = [{"role": "user", "content": request.prompt}]
        else:
            return OllamaGenerationResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response="Error: Prompt or messages are required.",
                done=True
            )

        if request.format == "json":
            payload["response_format"] = {"type": "json_object"}

        if request.options:
            if "temperature" in request.options: payload["temperature"] = request.options["temperature"]
            if "top_p" in request.options: payload["top_p"] = request.options["top_p"]
            if "max_tokens" in request.options: payload["max_tokens"] = request.options["max_tokens"]

        endpoint = "/chat/completions"
        start_time = time.time()

        try:
            api_response = await self.client.post(endpoint, json=payload)
            api_response.raise_for_status() 
            
            data = api_response.json()
            content = data['choices'][0]['message']['content']
            
            total_duration_ns = int((time.time() - start_time) * 1_000_000_000) # nanoseconds
            
            # Ollama usage stats if available from OpenAI (e.g. token counts)
            # prompt_tokens = data.get('usage', {}).get('prompt_tokens')
            # completion_tokens = data.get('usage', {}).get('completion_tokens')

            if request.prompt and not request.messages: # /api/generate style
                ollama_response = OllamaGenerationResponse(
                    model=request.model, # Return the originally requested model name
                    created_at=datetime.now(timezone.utc).isoformat(),
                    response=content,
                    done=True,
                    total_duration=total_duration_ns,
                    # prompt_eval_count=prompt_tokens,
                    # eval_count=completion_tokens
                )
            else: # /api/chat style
                ollama_response = OllamaGenerationResponse(
                    model=request.model,
                    created_at=datetime.now(timezone.utc).isoformat(),
                    message=OllamaGenerationResponseContent(role="assistant", content=content),
                    done=True,
                    total_duration=total_duration_ns,
                    # prompt_eval_count=prompt_tokens,
                    # eval_count=completion_tokens
                )
            return ollama_response
            
        except httpx.HTTPStatusError as e:
            error_content = e.response.text
            return OllamaGenerationResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response=f"Error from OpenAI: {e.response.status_code} - {error_content}",
                done=True
            )
        except httpx.RequestError as e:
            return OllamaGenerationResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response=f"HTTPX RequestError connecting to OpenAI: {str(e)}",
                done=True
            )
        except Exception as e_gen:
            return OllamaGenerationResponse(
                model=request.model,
                created_at=datetime.now(timezone.utc).isoformat(),
                response=f"Generic error during OpenAI non-stream: {str(e_gen)}",
                done=True
            )

    def _convert_ollama_messages_to_provider_format(self, messages: List[OllamaMessage]) -> List[Dict[str, Any]]:
        # OpenAI expects 'name' field for 'tool' role, and specific content structure for images.
        provider_messages = []
        for msg in messages:
            # Ensure role is one of 'system', 'user', 'assistant', 'tool' for OpenAI
            # Ollama typically uses 'system', 'user', 'assistant'.
            # If a 'tool' role message is passed from Ollama, it needs a tool_call_id.
            # If a 'function' role was used (older OpenAI), it would need 'name'.
            # For now, direct role mapping is assumed.
            
            current_message_content: Any # Can be string or list of parts for multimodal

            if msg.images and msg.role == "user": # Images are typically part of user messages for OpenAI vision
                # OpenAI expects content to be an array of parts for multimodal messages
                content_parts = [{"type": "text", "text": msg.content}]
                for img_base64 in msg.images:
                    # OpenAI gpt-4-vision-preview expects image_url in "data:image/jpeg;base64,{base64_image_data}" format
                    # We assume img_base64 is just the raw base64 data.
                    # A more robust solution would check/add the data URI prefix if missing.
                    # Defaulting to jpeg, though png/webp/gif are also supported.
                    image_url_part = {
                        "type": "image_url", 
                        "image_url": {"url": f"data:image/jpeg;base64,{img_base64}"}
                    }
                    content_parts.append(image_url_part)
                current_message_content = content_parts
            else:
                current_message_content = msg.content

            provider_message = {"role": msg.role, "content": current_message_content}
            provider_messages.append(provider_message)
        return provider_messages
