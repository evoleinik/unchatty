#!/usr/bin/env python3
"""Score a reply for readability. Mechanical, no LLM."""
import re, sys, pathlib

def score(text):
    # strip fenced code blocks and markdown tables - they are exempt by the rule
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    text = "\n".join(l for l in text.split("\n") if not l.strip().startswith("|"))
    words = len(text.split())
    # a line break ends a sentence too, else a bullet list scores as one huge sentence
    sents = [s for s in re.split(r"(?<=[.!?])\s+|\n+", text.strip()) if len(s.split()) > 2]
    n = len(sents) or 1
    lens = [len(s.split()) for s in sents]
    per100 = lambda c: round(c * 100 / max(words, 1), 1)
    return {
        "words": words,
        "sentences": n,
        "mean_words_per_sentence": round(sum(lens) / n, 1),
        "longest_sentence": max(lens) if lens else 0,
        "sentences_over_25w": sum(1 for L in lens if L > 25),
        # a dash right after a bold label is a list separator, not a packed sentence.
        # count only the mid-sentence splice, which is the thing that hurts to read.
        "splice_dash_per100w": per100(len(re.findall(r"(?<!\*)\s—\s", re.sub(r"^\s*[-*]?\s*\*\*[^*]+\*\*\s—", " ", text, flags=re.M)))),
        "all_emdash_per100w": per100(text.count("—")),
        "semicolon_per100w": per100(text.count(";")),
        "headers": len(re.findall(r"^#{1,6} ", text, flags=re.M)),
    }

if __name__ == "__main__":
    for p in sys.argv[1:]:
        t = pathlib.Path(p).read_text()
        s = score(t)
        print(f"{pathlib.Path(p).name:34s} " + "  ".join(f"{k}={v}" for k, v in s.items()))
