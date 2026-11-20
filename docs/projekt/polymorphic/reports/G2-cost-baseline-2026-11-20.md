# G2 cost baseline — 2026-11-20

Mock/local stack. Not a commercial claim. Keyed LLM cost is separate (BK-C).

```json
{
  "g2": "cost-baseline",
  "port": 8799,
  "wallMs": 35,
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
      "ms": 2
    }
  ],
  "ledger": {
    "entries": 18,
    "tokensIn": 1440,
    "tokensOut": 2367,
    "milliOre": 0,
    "byCategory": {
      "G": {
        "tokensIn": 1440,
        "tokensOut": 2367,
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
    "contentHash": "sha256:5098749e21db547502aeba44a001e189960a8a5600f9b19843253a1cb78489d9"
  },
  "forbiddenDiff": {
    "exit": "ok",
    "atomSetHash": "sha256:7b778788c5939050b1d1c3cbcaae4ad6e7c07f2680f6915598a2f9852d8d6648"
  },
  "exit": "ok"
}
```

Exit: **ok**
