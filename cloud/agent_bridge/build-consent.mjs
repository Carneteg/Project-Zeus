import { build } from 'esbuild';
await build({entryPoints:['consent-browser.mjs'],bundle:true,format:'iife',platform:'browser',outfile:'public/oauth-client.js',minify:true,legalComments:'none',sourcemap:false});
