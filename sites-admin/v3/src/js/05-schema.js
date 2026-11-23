// Kontraktsgrinden, samma funktion som src/js/01-keys.js (test-v3-nav.cjs kräver att de är lika).
function schemaCheck(s,v) {
  if (s.const!==undefined && v!==s.const) return false;
  if (s.enum && !s.enum.includes(v)) return false;
  if(s.type) {
    const t=Array.isArray(s.type)?s.type:[s.type];
    if(!t.some(x=>x==='null'?v===null:x==='array'?Array.isArray(v):x==='object'?v!==null&&typeof v==='object'&&!Array.isArray(v):x==='integer'?Number.isInteger(v):x==='number'?typeof v==='number'&&Number.isFinite(v):typeof v===x))return false;
  }
  if(typeof v==='string' && ((s.minLength!==undefined&&[...v].length<s.minLength)||(s.maxLength!==undefined&&[...v].length>s.maxLength)||(s.pattern&&!new RegExp(s.pattern).test(v))))return false;
  if(typeof v==='number' && ((s.minimum!==undefined&&v<s.minimum)||(s.maximum!==undefined&&v>s.maximum)))return false;
  if(Array.isArray(v) && ((s.minItems!==undefined&&v.length<s.minItems)||(s.maxItems!==undefined&&v.length>s.maxItems)||(s.uniqueItems&&new Set(v.map(x=>JSON.stringify(x))).size!==v.length)||v.some(x=>s.items&&!schemaCheck(s.items,x))))return false;
  if(v!==null&&typeof v==='object'&&!Array.isArray(v)) {
    if((s.required||[]).some(k=>!Object.hasOwn(v,k)))return false;
    if(Object.entries(v).some(([k,x])=>s.properties?.[k]?!schemaCheck(s.properties[k],x):s.additionalProperties===false))return false;
  }
  return true;
}
// Första fältet som bryter mot schemat (punktstig). null när raden är giltig.
// Används när en enda trasig rad inte får stoppa hela listan (Idéer).
function schemaFel(s,v,stig=''){
  const har=stig||'(rot)';
  if(s.const!==undefined&&v!==s.const)return har;
  if(s.enum&&!s.enum.includes(v))return har;
  if(s.type){
    const t=Array.isArray(s.type)?s.type:[s.type];
    if(!t.some(x=>x==='null'?v===null:x==='array'?Array.isArray(v):x==='object'?v!==null&&typeof v==='object'&&!Array.isArray(v):x==='integer'?Number.isInteger(v):x==='number'?typeof v==='number'&&Number.isFinite(v):typeof v===x))return har;
  }
  if(typeof v==='string'&&((s.minLength!==undefined&&[...v].length<s.minLength)||(s.maxLength!==undefined&&[...v].length>s.maxLength)||(s.pattern&&!new RegExp(s.pattern).test(v))))return har;
  if(typeof v==='number'&&((s.minimum!==undefined&&v<s.minimum)||(s.maximum!==undefined&&v>s.maximum)))return har;
  if(Array.isArray(v)){
    if((s.minItems!==undefined&&v.length<s.minItems)||(s.maxItems!==undefined&&v.length>s.maxItems)||(s.uniqueItems&&new Set(v.map(x=>JSON.stringify(x))).size!==v.length))return har;
    if(s.items){for(let i=0;i<v.length;i++){const f=schemaFel(s.items,v[i],stig?stig+'['+i+']':'['+i+']');if(f)return f;}}
  }
  if(v!==null&&typeof v==='object'&&!Array.isArray(v)){
    for(const k of(s.required||[])){if(!Object.hasOwn(v,k))return stig?stig+'.'+k:k;}
    for(const [k,x] of Object.entries(v)){
      const nasta=stig?stig+'.'+k:k;
      if(s.properties?.[k]){const f=schemaFel(s.properties[k],x,nasta);if(f)return f;}
      else if(s.additionalProperties===false)return nasta;
    }
  }
  return null;
}
