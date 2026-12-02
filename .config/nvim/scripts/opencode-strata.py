import json
import os
import sys
from urllib.request import urlopen


BASE_URL = "http://127.0.0.1:8081/v1"


def strata_config():
    with urlopen(f"{BASE_URL}/models", timeout=3) as response:
        models = json.load(response)["data"]
    if not isinstance(models, list) or len(models) != 1:
        raise ValueError("expected Strata to serve exactly one model")

    model = models[0]["id"]
    context = models[0]["max_model_len"]
    if not isinstance(model, str) or not model.strip():
        raise ValueError("Strata did not report a valid model ID")
    if type(context) is not int or context < 1024:
        raise ValueError("Strata did not report a valid max_model_len")

    # Reserve generation space using the same budget as AnyAI's CI benchmark.
    output_limit = min(context // 4, max(4096, context // 8))
    input_limit = context - output_limit
    return {
        "model": f"strata/{model}",
        "compaction": {"auto": True, "buffer": "15%"},
        "providers": {
            "strata": {
                "name": "Strata (local)",
                "package": "@opencode/ai/providers/openai-compatible",
                "settings": {"baseURL": BASE_URL, "apiKey": "strata-local"},
                "models": {
                    model: {
                        "type": "chat",
                        "capabilities": {"tools": True, "input": ["text"], "output": ["text"]},
                        "compatibility": {"reasoningField": "reasoning_content"},
                        "limit": {"context": context, "input": input_limit, "output": output_limit},
                    },
                },
            },
        },
    }


def main():
    try:
        config = strata_config()
    except (OSError, KeyError, TypeError, ValueError) as exc:
        sys.exit(f"Could not read Strata model from {BASE_URL}/models: {exc}")

    env = os.environ.copy()
    env["OPENCODE_CONFIG_CONTENT"] = json.dumps(config)
    env["SIDEKICK_OPENCODE_STRATA"] = "1"
    try:
        os.execvpe("opencode", ["opencode", "--standalone", *sys.argv[1:]], env)
    except OSError as exc:
        sys.exit(f"Could not start OpenCode: {exc}")


if __name__ == "__main__":
    main()
