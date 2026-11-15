import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  allowLocalOtpDebug,
  isSupabaseDatabaseUrl,
  resolveLaniSide,
  resolveSideDatabaseUrl,
} from './side.js';

const supabase = 'postgresql://lani_app.example@aws-1-eu-central-1.pooler.supabase.com:5432/postgres';
const homeserver = 'postgresql://lanicenter@127.0.0.1:5432/lanicenter';

describe('lani side', () => {
  it('keeps production on the public homeserver side', () => {
    assert.equal(resolveLaniSide({ NODE_ENV: 'production', LANI_SIDE: 'work' }), 'public');
    assert.equal(resolveLaniSide({ NODE_ENV: 'prod', LANI_SIDE: 'test' }), 'public');
  });

  it('uses work for day-to-day and public when asked', () => {
    assert.equal(resolveLaniSide({}), 'work');
    assert.equal(resolveLaniSide({ LANI_SIDE: 'test' }), 'work');
    assert.equal(resolveLaniSide({ LANI_SIDE: 'public' }), 'public');
  });

  it('refuses to mix the databases', () => {
    assert.equal(isSupabaseDatabaseUrl(supabase), true);
    assert.equal(isSupabaseDatabaseUrl(homeserver), false);
    assert.equal(
      resolveSideDatabaseUrl('work', { DATABASE_URL_WORK: supabase, DATABASE_URL: homeserver }),
      supabase
    );
    assert.equal(
      resolveSideDatabaseUrl('public', { DATABASE_URL_PUBLIC: homeserver, DATABASE_URL: supabase }),
      homeserver
    );
    assert.throws(() => resolveSideDatabaseUrl('work', { DATABASE_URL: homeserver }), /Supabase/);
    assert.throws(() => resolveSideDatabaseUrl('public', { DATABASE_URL: supabase }), /homeserver/);
  });

  it('returns a login code only to the loopback work side', () => {
    assert.equal(allowLocalOtpDebug({ LANI_SIDE: 'work' }, true), true);
    assert.equal(allowLocalOtpDebug({ LANI_SIDE: 'work' }, false), false);
    assert.equal(allowLocalOtpDebug({ LANI_SIDE: 'public' }, true), false);
    assert.equal(allowLocalOtpDebug({ NODE_ENV: 'production', LANI_SIDE: 'work' }, true), false);
  });
});
