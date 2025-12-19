from .providers.base_provider import BaseProvider
from .providers.openai_provider import OpenAIProvider
# Import other providers here as they are created and implemented
# from .providers.anthropic_provider import AnthropicProvider
# from .providers.mistral_provider import MistralProvider
# from .providers.groq_provider import GroqProvider

# This __all__ list defines what symbols are exported when 'from app.providers import *' is used.
# It's good practice for package management.
__all__ = [
    "BaseProvider",
    "OpenAIProvider",
    # "AnthropicProvider",
    # "MistralProvider",
    # "GroqProvider",
]

# You could also maintain a PROVIDER_REGISTRY here if you prefer,
# mapping model name prefixes or keywords to provider classes.
# For example:
# PROVIDER_CLASSES = {
# "openai": OpenAIProvider,
# "gpt-": OpenAIProvider,
# "anthropic": AnthropicProvider, # When implemented
# "claude-": AnthropicProvider, # When implemented
# }