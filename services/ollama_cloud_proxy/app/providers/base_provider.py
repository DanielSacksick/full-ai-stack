from abc import ABC, abstractmethod
from typing import AsyncGenerator, List, Dict, Any, Optional

# Import the Pydantic models we defined earlier
# These are used for type hinting and ensuring data consistency
from app.models import (
    OllamaGenerationRequest,
    OllamaGenerationResponse,
    OllamaStreamResponse,
    OllamaMessage
)

class BaseProvider(ABC):
    """
    Abstract Base Class for LLM providers.
    All specific provider implementations (OpenAI, Anthropic, etc.) should inherit
    from this class and implement its abstract methods.
    """

    def __init__(self, api_key: str, base_url: Optional[str] = None):
        """
        Initializes the provider with an API key and an optional base URL.
        
        Args:
            api_key (str): The API key for the LLM provider.
            base_url (Optional[str]): The base URL for the provider's API.
                                      Can be overridden by specific providers if needed.
        """
        if not api_key:
            raise ValueError(f"{self.__class__.__name__} requires an API key.")
        self.api_key = api_key
        self.base_url = base_url

    @abstractmethod
    async def generate_stream(
        self, request: OllamaGenerationRequest
    ) -> AsyncGenerator[OllamaStreamResponse, None]:
        """
        Generates a stream of responses based on the Ollama-style request.
        This method must be implemented by concrete provider classes.
        It should yield OllamaStreamResponse objects.
        
        Args:
            request (OllamaGenerationRequest): The request object containing model,
                                               prompt/messages, and other parameters.
        
        Yields:
            OllamaStreamResponse: Chunks of the response in a format compatible
                                  with Ollama's streaming output.
        """
        # This is a placeholder for the abstract method.
        # It's here to make the linter happy and indicate it's an async generator.
        if False: # pragma: no cover
            yield

    @abstractmethod
    async def generate_non_stream(
        self, request: OllamaGenerationRequest
    ) -> OllamaGenerationResponse:
        """
        Generates a single, complete response based on the Ollama-style request.
        This method must be implemented by concrete provider classes.
        It should return an OllamaGenerationResponse object.
        
        Args:
            request (OllamaGenerationRequest): The request object containing model,
                                               prompt/messages, and other parameters.
        
        Returns:
            OllamaGenerationResponse: The complete response in a format compatible
                                      with Ollama's non-streaming output.
        """
        pass

    def _convert_ollama_messages_to_provider_format(
        self, messages: List[OllamaMessage]
    ) -> List[Dict[str, Any]]:
        """
        Helper method to convert a list of OllamaMessage objects to a format
        suitable for the specific LLM provider's API.
        
        This default implementation creates a list of dictionaries.
        Specific providers can override this if their message format differs
        (e.g., different role names, content structure for multimodal input).
        
        Args:
            messages (List[OllamaMessage]): A list of messages in Ollama format.
        
        Returns:
            List[Dict[str, Any]]: A list of messages formatted for the provider.
        """
        return [msg.model_dump(exclude_none=True) for msg in messages]

    def _get_model_name(self, ollama_model_name: str, model_mapping: Dict[str, str]) -> str:
        """
        Helper method to get the actual provider-specific model name.
        It uses the model_mapping from the global settings.
        
        Args:
            ollama_model_name (str): The model name received in the Ollama request.
            model_mapping (Dict[str, str]): The mapping dictionary from config.
        
        Returns:
            str: The provider-specific model name.
        """
        return model_mapping.get(ollama_model_name.lower(), ollama_model_name)
