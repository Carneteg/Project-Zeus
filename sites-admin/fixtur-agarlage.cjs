// Stubbdata för källan zeus_agarlage() (migration 420) i klientproven. Formen följer
// contracts/rpc/zeus_agarlage.response.schema.json; talen är syntetiska. Bara proven läser filen.
'use strict';
const U = (n) => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
module.exports = function agarlage({ vantar = 3, hanteras = 1, felko = 90, felkoZeus = 40, tak = 5000, zeus = 2000,
  forbrukat = 231.2, zeusForbrukat = 145.4, projekt = [], poster = null, delar = [] } = {}) {
  const p = poster || [
    ...Array.from({ length: vantar }, (_, i) => ({ nyckel: 'ko-' + U(9000 + i), kalla: 'ko', klass: 'beslut', orsak: 'Väntar på ditt svar.', osaker: false })),
    ...Array.from({ length: hanteras }, (_, i) => ({ nyckel: 'arbete-steg-' + i, kalla: 'arbete', klass: 'hanteras', orsak: 'Procedur.', osaker: false })),
  ];
  return {
    version: 420,
    genererad_at: '2026-12-06T17:00:00Z',
    vantar: { antal: p.filter((x) => x.klass === 'beslut' && !x.osaker).length, hanteras: p.filter((x) => x.klass === 'hanteras').length,
      osakra: 0, avgjorda: 0, agarfragor_lasta: true, projekt_utan_lage: 0,
      kallor: { ko: vantar, lage: 0, drift: 0, arbete: hanteras, arende: 0 }, poster: p },
    felko: { antal: felko, per_arbetsyta: { zeus: felkoZeus, projekt: felko - felkoZeus }, kalla: 'count(*) ur zeus_felko' },
    halsa: { regler: [{ regel: 'natt', lage: 'rott' }], roda: 1, kalla: 'zeus_halsa' },
    drift: { delar, genererad_at: '2026-12-06T17:00:00Z', fel: null, kalla: 'zeus_driftstatus()' },
    projekt,
    kostnad: {
      manad_start: '2026-11-30T23:00:00Z',
      totaltak: { etikett: 'Totaltak för hela Zeus', kalla: 'zeus_installningar budget.manadstak_totalt_sek', tak_sek: tak,
        forbrukat_sek: forbrukat, forbrukat_status: forbrukat === null ? 'okand' : 'faktisk', kvar_sek: tak === null || forbrukat === null ? null : tak - forbrukat },
      zeus_egen: { etikett: 'Zeus egen drift', kalla: 'zeus_workspaces.monthly_budget_sek (zeus)', budget_sek: zeus,
        forbrukat_sek: zeusForbrukat, forbrukat_status: zeusForbrukat === null ? 'okand' : 'faktisk', kvar_sek: zeus === null || zeusForbrukat === null ? null : zeus - zeusForbrukat },
      reserverad_sek: 0, okand_kostnad_antal: 0,
    },
    omraden: {
      vakter: { oppna_arenden: 53, stangda_7d: 12, jobb_utan_puls: 7, kanda_fel: 0, roda_regler: 6, vakternas_arenden: 2, stoppvaktens_fragor: 0, natt: { lage: 'rott', sedan: '2026-12-06T02:15:00Z', fynd: 1 } },
      bygge: { korningar_idag: 4, pagar: 1, klara_idag: 2, ordrar: { planerad: 3, byggs: 1, godkand: 9, fel: 2 }, rokprov: { natt: '2026-12-06', steg: 'mergad', nadde_malet: true, avslut: 'klar' } },
      granskning: { oppna_pr: 5, ci_rod: 1, mergade_24h: 3, tekniska_oppna: null, tekniska_over_24h: null, tekniska_vecka: null },
    },
    motsagelser: [],
  };
};
module.exports.U = U;
