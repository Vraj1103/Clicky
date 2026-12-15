import Foundation

/// Present only known, actionable errors. Never include a response body, credentials or a request URL.
public enum CuefinError: Error, LocalizedError, Equatable, Sendable {
    case invalidEndpoint, invalidModel, missingKey, invalidKey
    case invalidVoice, invalidInput, invalidImage, unexpectedImage, invalidAudio, emptySpeech, emptyResponse
    case http(Int), offline, timedOut, connection, redirected, invalidResponse, responseTooLarge
    case providerFailure, filtered, truncated

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint: return "Use an HTTPS base URL without a query or credentials. HTTP works on localhost, 127.0.0.1 and [::1]."
        case .invalidModel: return "Enter the model ID from your provider. For Gemini, omit the models/ prefix."
        case .missingKey: return "Add an API key for this endpoint in Settings. Local servers can run without a key."
        case .invalidKey: return "Check the API key for spaces or line breaks."
        case .invalidVoice: return "Enter the provider’s voice ID in Voice settings."
        case .invalidInput: return "Enter a question up to 12,000 characters."
        case .invalidImage: return "The screen image could not be prepared. Try a smaller region."
        case .unexpectedImage: return "Screen sharing is disabled for this model."
        case .invalidAudio: return "Audio could not be prepared. Choose a different microphone or try typing."
        case .emptySpeech: return "I didn’t catch that. Try speaking a little longer."
        case .emptyResponse: return "The model sent no answer. Check its capabilities and output limit."
        case .http(let code):
            switch code {
            case 400, 422: return "Request rejected (\(code)). Check the model ID and API format. For a text model, turn off screen sharing."
            case 401, 403: return "Access denied (\(code)). Check the key, model access and billing."
            case 402: return "Your provider requires credit. Check your balance or change provider."
            case 404: return "Model or route not found (404). Check the base URL and model ID."
            case 413: return "Request too large (413). Try a smaller screen region or a new chat."
            case 429: return "Provider limit reached (429). Check your quota or wait and try again."
            case 500...599: return "Provider temporarily unavailable (\(code)). Try again in a moment."
            default: return "The provider returned HTTP \(code). Check your endpoint and model."
            }
        case .offline: return "You appear to be offline. Reconnect or choose a local model."
        case .timedOut: return "The provider timed out. Check its status or load the local model first."
        case .connection: return "Couldn’t reach the provider. Check the base URL, certificate and server."
        case .redirected: return "Redirect blocked to protect your data. Set the final API URL directly."
        case .invalidResponse: return "Unexpected response. Check the API format or switch off streaming."
        case .responseTooLarge: return "The response exceeded the safety limit. Ask for a shorter answer."
        case .providerFailure: return "The provider reported an error. Check your model, balance and input format."
        case .filtered: return "The provider declined this request. Try rephrasing it."
        case .truncated: return "The reply was cut short. Try a shorter question or a model with a larger output limit."
        }
    }
}
