from pydantic import BaseModel, Field
from typing import List, Optional, Dict, Any

class OllamaMessage(BaseModel):
    role: str
    content: str
    images: Optional[List[str]] = None

class OllamaGenerationRequest(BaseModel):
    model: str
    prompt: Optional[str] = None # Used for /api/generate
    messages: Optional[List[OllamaMessage]] = None # Used for /api/chat
    stream: Optional[bool] = False
    format: Optional[str] = None # e.g., "json"
    options: Optional[Dict[str, Any]] = None # Ollama-specific options
    keep_alive: Optional[str] = None # Ollama-specific, often for keeping models loaded

class OllamaGenerationResponseContent(BaseModel):
    role: Optional[str] = "assistant" # For /api/chat
    content: str

class OllamaGenerationResponse(BaseModel):
    model: str
    created_at: str
    # For non-streaming /api/generate
    response: Optional[str] = None 
    # For non-streaming /api/chat
    message: Optional[OllamaGenerationResponseContent] = None 
    done: bool
    # Optional fields for context and performance, mirroring Ollama's output
    total_duration: Optional[int] = None
    load_duration: Optional[int] = None
    prompt_eval_count: Optional[int] = None
    prompt_eval_duration: Optional[int] = None
    eval_count: Optional[int] = None
    eval_duration: Optional[int] = None
    context: Optional[List[int]] = None # If using /api/generate with context

# Model for streaming responses, mirroring Ollama's stream objects
class OllamaStreamResponse(BaseModel):
    model: str
    created_at: str
    # For /api/generate stream, 'response' key holds the content chunk
    response: Optional[str] = None 
     # For /api/chat stream, 'message' key holds an OllamaMessage object with the chunk
    message: Optional[OllamaMessage] = None
    done: bool
    # Optional fields from Ollama stream output
    total_duration: Optional[int] = None # Typically sent only with done=True
    load_duration: Optional[int] = None
    prompt_eval_count: Optional[int] = None
    prompt_eval_duration: Optional[int] = None
    eval_count: Optional[int] = None
    eval_duration: Optional[int] = None
    context: Optional[List[int]] = None # Typically sent only with done=True for /api/generate