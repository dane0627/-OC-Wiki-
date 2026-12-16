// TEST / REFERENCE ONLY: no provider has been selected. Do not expose as a live endpoint.
// This example models providers that sign `timestamp.rawBody` with HMAC-SHA256.
// Replace the canonicalization and signature header with the chosen provider's official spec.
export async function verifyExample({rawBody,timestamp,signature,secret,now=Math.floor(Date.now()/1000)}){
 if(typeof secret!=='string'||secret.length<32||!Number.isSafeInteger(Number(timestamp))||Math.abs(now-Number(timestamp))>300||!/^[a-f0-9]{64}$/i.test(signature||'')||typeof rawBody!=='string'||rawBody.length>65536)return false;
 const enc=new TextEncoder(),key=await crypto.subtle.importKey('raw',enc.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['verify']);
 return crypto.subtle.verify('HMAC',key,Uint8Array.from(signature.match(/../g),h=>parseInt(h,16)),enc.encode(timestamp+'.'+rawBody));
}
// Even a valid signature must not grant anything until the provider API confirms:
// merchant/account identity, settled payment status, matching server-side order ID,
// KRW currency and server-side price, and unique provider event/payment identifiers.
// Use a DB transaction + unique event id to make fulfillment idempotent.
