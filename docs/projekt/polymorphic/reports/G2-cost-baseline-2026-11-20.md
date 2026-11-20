# G2 cost baseline — 2026-11-20

Mock/local stack. Not a commercial claim. Keyed LLM cost is separate (BK-C).

```json
{
  "g2": "cost-baseline",
  "port": 18100,
  "wallMs": 35,
  "fixtures": [
    {
      "id": "wedge-booking",
      "kind": "wedge",
      "ok": true,
      "ms": 25
    },
    {
      "id": "contrast-inventory",
      "kind": "contrast",
      "ok": true,
      "ms": 3
    }
  ],
  "ledger": {
    "entries": 7,
    "tokensIn": 490,
    "tokensOut": 851,
    "milliOre": 0,
    "byCategory": {
      "G": {
        "tokensIn": 490,
        "tokensOut": 851,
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
    "contentHash": "sha256:b35ba953d5a693032e4f3cc30ac0811b21e9c3e0b56766179fa3b489a82a4eed"
  },
  "forbiddenDiff": {
    "exit": "ok",
    "atomSetHash": "sha256:7b778788c5939050b1d1c3cbcaae4ad6e7c07f2680f6915598a2f9852d8d6648"
  },
  "exit": "ok"
}
```

Exit: **ok**
