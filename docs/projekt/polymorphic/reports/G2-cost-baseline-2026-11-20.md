# G2 cost baseline — 2026-11-20

Mock/local stack. Not a commercial claim. Keyed LLM cost is separate (BK-C).

```json
{
  "g2": "cost-baseline",
  "port": 8799,
  "wallMs": 41,
  "fixtures": [
    {
      "id": "wedge-booking",
      "kind": "wedge",
      "ok": true,
      "ms": 26
    },
    {
      "id": "contrast-inventory",
      "kind": "contrast",
      "ok": true,
      "ms": 8
    }
  ],
  "ledger": {
    "entries": 10,
    "tokensIn": 800,
    "tokensOut": 1315,
    "milliOre": 0,
    "byCategory": {
      "G": {
        "tokensIn": 800,
        "tokensOut": 1315,
        "milliOre": 0
      },
      "B": {
        "tokensIn": 0,
        "tokensOut": 0,
        "milliOre": 0
      },
      "E": {
        "tokensIn": 0,
        "tokensOut": 0,
        "milliOre": 0
      },
      "V": {
        "tokensIn": 0,
        "tokensOut": 0,
        "milliOre": 0
      }
    },
    "contentHash": "sha256:2e7aded77779ceb0ad6f0c12b3ed7e0ff35e96059c77af766e4bce4b3923f04f"
  },
  "forbiddenDiff": {
    "exit": "ok",
    "atomSetHash": "sha256:7b778788c5939050b1d1c3cbcaae4ad6e7c07f2680f6915598a2f9852d8d6648"
  },
  "exit": "ok"
}
```

Exit: **ok**
