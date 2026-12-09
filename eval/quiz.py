#!/usr/bin/env python3
"""Runs the spelling quiz against OpenAI models with the app's own instructions.

Usage: OPENAI_API_KEY=... python3 eval/quiz.py gpt-6-luna gpt-6.2-sol
       INSTRUCTIONS=eval/instructions_v1.txt python3 eval/quiz.py gpt-6-luna
Prints the score per model and category, and every miss.
"""
import concurrent.futures as cf
import json
import os
import statistics
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from cases import CASES  # noqa: E402

# INSTRUCTIONS=path overrides the app's instructions, to compare drafts.
INSTRUCTIONS_PATH = os.environ.get("INSTRUCTIONS") or os.path.join(HERE, "..", "Resources", "instructions.txt")
INSTRUCTIONS = open(INSTRUCTIONS_PATH, encoding="utf-8").read()
KEY = os.environ.get("OPENAI_API_KEY") or sys.exit("set OPENAI_API_KEY")


def correct(model, text):
    body = {"model": model, "instructions": INSTRUCTIONS, "input": text,
            "store": False, "reasoning": {"effort": "low"}}
    request = urllib.request.Request(
        "https://api.openai.com/v1/responses", json.dumps(body).encode(),
        {"Content-Type": "application/json", "Authorization": f"Bearer {KEY}"})
    for attempt in range(3):
        try:
            started = time.time()
            data = json.load(urllib.request.urlopen(request, timeout=60))
            elapsed = time.time() - started
            text = "".join(
                part.get("text", "")
                for item in data["output"] if item.get("type") == "message"
                for part in item["content"] if part.get("type") == "output_text")
            return elapsed, text.strip()
        except urllib.error.HTTPError as error:
            if error.code < 500 or attempt == 2:
                raise
            time.sleep(1)


def passes(case, output):
    _, source, must, must_not, same = case
    if same:
        return output == source
    if any(not any(alt in output for alt in m.split("|")) for m in must):
        return False
    for bad in must_not:
        if bad.endswith("$") and output.endswith(bad[:-1]):
            return False
        if not bad.endswith("$") and bad in output:
            return False
    return True


def main(models):
    for model in models:
        with cf.ThreadPoolExecutor(8) as pool:
            rows = list(pool.map(lambda case: (case, *correct(model, case[1])), CASES))
        by_category = {}
        for case, _, output in rows:
            by_category.setdefault(case[0], []).append(passes(case, output))
        total = sum(sum(v) for v in by_category.values())
        median = statistics.median(elapsed for _, elapsed, _ in rows)
        categories = "  ".join(f"{k} {sum(v)}/{len(v)}" for k, v in by_category.items())
        print(f"\n== {model}: {total}/{len(CASES)}  (median {median:.2f}s)  {categories}")
        for case, _, output in rows:
            if not passes(case, output):
                print(f"   ✗ [{case[0]}] {case[1]}  →  {output}")


if __name__ == "__main__":
    main(sys.argv[1:] or ["gpt-5.6-luna", "gpt-6.2-astra"])
