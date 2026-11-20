/**
 * G3 scaffolding — offers + payment intent interface.
 * No Stripe keys, no money movement (BK-C). Records local intents only.
 */
import { jcsHash } from "../pcs/jcs";

export interface OfferPackage {
  id: string;
  name: string;
  /** Price in öre; display only until BK-C payment is enabled */
  priceOre: number;
  currency: "SEK";
  hypothesis: string;
}

export const G3_OFFER_HYPOTHESES: OfferPackage[] = [
  {
    id: "pilot-monthly",
    name: "Pilot månad",
    priceOre: 49000,
    currency: "SEK",
    hypothesis: "Designpartner betalar för avgränsad wedge-demo",
  },
  {
    id: "seat-builder",
    name: "Builder-säte",
    priceOre: 99000,
    currency: "SEK",
    hypothesis: "Per-säte för team som bygger DNA-modeller",
  },
];

export type PaymentIntentState = "recorded" | "blocked_bk_c" | "simulated_paid";

export interface PaymentIntent {
  id: string;
  offerId: string;
  partnerId: string;
  state: PaymentIntentState;
  createdAt: string;
  contentHash: string;
}

export class OfferBook {
  private intents: PaymentIntent[] = [];

  listOffers(): OfferPackage[] {
    return structuredClone(G3_OFFER_HYPOTHESES);
  }

  /**
   * Records a payment intent. Never charges a card.
   * With POLY_G3_SIMULATE_PAY=1 marks simulated_paid; else blocked_bk_c.
   */
  recordIntent(offerId: string, partnerId: string): PaymentIntent {
    const offer = G3_OFFER_HYPOTHESES.find((o) => o.id === offerId);
    if (!offer) throw new Error(`unknown offer ${offerId}`);
    const simulate = process.env.POLY_G3_SIMULATE_PAY === "1";
    const body = { offerId, partnerId, priceOre: offer.priceOre };
    const intent: PaymentIntent = {
      id: `pi_${this.intents.length + 1}`,
      offerId,
      partnerId,
      state: simulate ? "simulated_paid" : "blocked_bk_c",
      createdAt: new Date().toISOString(),
      contentHash: jcsHash(body),
    };
    this.intents.push(intent);
    return structuredClone(intent);
  }

  listIntents(): PaymentIntent[] {
    return this.intents.map((i) => structuredClone(i));
  }
}
