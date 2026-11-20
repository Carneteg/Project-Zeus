# G2 cost baseline — 2026-11-20

Mock/local stack. Not a commercial claim. Keyed LLM cost is separate (BK-C).

```json
{
  "g2": "cost-baseline",
  "port": 8799,
  "wallMs": 33,
  "fixtures": [
    {
      "id": "wedge-booking",
      "kind": "wedge",
      "ok": true,
      "ms": 24
    },
    {
      "id": "contrast-inventory",
      "kind": "contrast",
      "ok": true,
      "ms": 2
    }
  ],
  "ledger": {
    "entries": 26,
    "tokensIn": 2080,
    "tokensOut": 3419,
    "milliOre": 0,
    "byCategory": {
      "G": {
        "tokensIn": 2080,
        "tokensOut": 3419,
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
    "contentHash": "sha256:e8f362608c502554c3015a7b8298caf14b19be5ffcf9872b3e4403ffe0078f20"
  },
  "forbiddenDiff": {
    "exit": "ok",
    "atomSetHash": "sha256:7b778788c5939050b1d1c3cbcaae4ad6e7c07f2680f6915598a2f9852d8d6648"
  },
  "exit": "ok"
}
```

Exit: **ok**
