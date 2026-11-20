# G2 cost baseline — 2026-11-20

Mock/local stack. Not a commercial claim. Keyed LLM cost is separate (BK-C).

```json
{
  "g2": "cost-baseline",
  "port": 18605,
  "wallMs": 37,
  "fixtures": [
    {
      "id": "wedge-booking",
      "kind": "wedge",
      "ok": true,
      "ms": 27
    },
    {
      "id": "contrast-inventory",
      "kind": "contrast",
      "ok": true,
      "ms": 3
    }
  ],
  "ledger": {
    "entries": 6,
    "tokensIn": 480,
    "tokensOut": 789,
    "milliOre": 0,
    "byCategory": {
      "G": {
        "tokensIn": 480,
        "tokensOut": 789,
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
    "contentHash": "sha256:d100b576994099697db3aa0465a8f7897047dac8b1a9887f443b0638047c5e62"
  },
  "forbiddenDiff": {
    "exit": "ok",
    "atomSetHash": "sha256:7b778788c5939050b1d1c3cbcaae4ad6e7c07f2680f6915598a2f9852d8d6648"
  },
  "exit": "ok"
}
```

Exit: **ok**
