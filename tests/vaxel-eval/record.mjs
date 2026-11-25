#!/usr/bin/env node
/** Mall för att spela in om fixturer. Gör ingenting utan VAXEL_EVAL_RECORD=1.
 *  Levande anrop hör hemma utanför CI och utanför det här uppdragets skrivområde. */
if (process.env.VAXEL_EVAL_RECORD !== '1') {
  console.error('Avbryter: sätt VAXEL_EVAL_RECORD=1 och kör utanför CI med lokala nycklar.');
  process.exit(2);
}
console.error('Inspelning är inte inkopplad i den här PR:en (skrivområde: bara tests/vaxel-eval/).');
process.exit(1);
