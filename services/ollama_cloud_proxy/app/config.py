import os
from dotenv import load_dotenv
from pydantic import BaseModel
from typing import Dict, Optional, Any

# Load environment variables from .env file
load_dotenv()

class Settings(BaseModel):
    # API Keys for different providers
    openai_api_key: str = os.getenv("OPENAI_API_KEY", "")
    anthropic_api_key: str = os.getenv("ANTHROPIC_API_KEY", "")
    mistral_api_key: str = os.getenv("MISTRAL_API_KEY", "")
    groq_api_key: str = os.getenv("GROQ_API_KEY", "")
    
    # Base URLs for different providers (with defaults)
    openai_base_url: str = os.getenv("OPENAI_BASE_URL", "https://api.openai.com/v1")
    anthropic_base_url: str = os.getenv("ANTHROPIC_BASE_URL", "https://api.anthropic.com")
    mistral_base_url: str = os.getenv("MISTRAL_BASE_URL", "https://api.mistral.ai/v1")
    groq_base_url: str = os.getenv("GROQ_BASE_URL", "https://api.groq.com/v1")
    
    # Model mapping from friendly names to provider-specific model names
    # Default mappings can be overridden via environment variables
    model_mapping: Dict[str, Dict[str, Any]] = {
        # OpenAI models
        "gpt-4": {"provider": "openai", "model": "gpt-4"},
        "gpt-4-turbo": {"provider": "openai", "model": "gpt-4-turbo-preview"},
        "gpt-3.5-turbo": {"provider": "openai", "model": "gpt-3.5-turbo"},
        
        # Anthropic models
        "claude-3-opus": {"provider": "anthropic", "model": "claude-3-opus-20240229"},
        "claude-3-sonnet": {"provider": "anthropic", "model": "claude-3-sonnet-20240229"},
        "claude-3-haiku": {"provider": "anthropic", "model": "claude-3-haiku-20240307"},
        
        # Mistral models
        "mistral-large": {"provider": "mistral", "model": "mistral-large-latest"},
        "mistral-medium": {"provider": "mistral", "model": "mistral-medium-latest"},
        "mistral-small": {"provider": "mistral", "model": "mistral-small-latest"},
        
        # Groq models
        "llama2-70b-groq": {"provider": "groq", "model": "llama2-70b-4096"},
        "mixtral-8x7b-groq": {"provider": "groq", "model": "mixtral-8x7b-32768"},
    }
    
    # Server configuration
    host: str = os.getenv("HOST", "0.0.0.0")
    port: int = int(os.getenv("PORT", "11435"))

# Create a global settings instance
settings = Settings()