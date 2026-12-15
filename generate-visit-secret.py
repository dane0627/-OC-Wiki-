#!/usr/bin/env python3
# Run locally, never commit the generated secret or put it in a frontend file.
import secrets, hashlib
v=secrets.token_hex(32)
print('Cloudflare Secret OC_VISIT_SECRET:',v)
print('Supabase SQL (hash only; after deploying Pages Functions):')
print("insert into oc_operator.visit_gateway2026(singleton,secret_hash,enabled) values (true,decode('"+hashlib.sha256(v.encode()).hexdigest()+"','hex'),true) on conflict(singleton) do update set secret_hash=excluded.secret_hash,enabled=true;")
