import json
import os
import time
import uuid
from pathlib import Path

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer


MODEL_NAME = "HuggingFaceTB/SmolLM2-360M-Instruct"
MAX_OUTPUT_TOKENS = 256


def init():
    global model, tokenizer

    model_root = Path(os.environ["AZUREML_MODEL_DIR"])
    model_dir = next(
        path.parent for path in model_root.rglob("model.safetensors")
    )
    tokenizer = AutoTokenizer.from_pretrained(model_dir, local_files_only=True)
    model = AutoModelForCausalLM.from_pretrained(
        model_dir,
        local_files_only=True,
        torch_dtype=torch.float32,
    )
    model.eval()


def run(raw_data):
    request = json.loads(raw_data)
    messages = request.get("messages")
    if not isinstance(messages, list) or not messages:
        raise ValueError("The request must contain a non-empty messages array.")

    prompt = tokenizer.apply_chat_template(
        messages,
        tokenize=False,
        add_generation_prompt=True,
    )
    inputs = tokenizer(prompt, return_tensors="pt")
    requested_tokens = request.get(
        "max_completion_tokens",
        request.get("max_tokens", 128),
    )
    max_tokens = min(int(requested_tokens), MAX_OUTPUT_TOKENS)
    temperature = float(request.get("temperature", 0.2))
    top_p = float(request.get("top_p", 0.9))

    with torch.inference_mode():
        generated = model.generate(
            **inputs,
            max_new_tokens=max_tokens,
            do_sample=temperature > 0,
            temperature=max(temperature, 0.01),
            top_p=top_p,
            pad_token_id=tokenizer.eos_token_id,
        )

    completion_tokens = generated.shape[1] - inputs["input_ids"].shape[1]
    content = tokenizer.decode(
        generated[0, inputs["input_ids"].shape[1] :],
        skip_special_tokens=True,
    ).strip()

    return {
        "id": f"chatcmpl-{uuid.uuid4().hex}",
        "object": "chat.completion",
        "created": int(time.time()),
        "model": MODEL_NAME,
        "choices": [
            {
                "index": 0,
                "message": {"role": "assistant", "content": content},
                "finish_reason": "stop",
            }
        ],
        "usage": {
            "prompt_tokens": inputs["input_ids"].shape[1],
            "completion_tokens": completion_tokens,
            "total_tokens": inputs["input_ids"].shape[1] + completion_tokens,
        },
    }