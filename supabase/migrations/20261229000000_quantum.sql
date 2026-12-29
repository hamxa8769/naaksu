-- The quantum-safe half of each person's signed prekey: an ML-KEM-768 public
-- key (FIPS 203) and its signature by the identity key. Null for older apps.

begin;

alter table naaksu.identity_keys
    add column kem_key bytea check (length(kem_key) = 1184),
    add column kem_sig bytea check (length(kem_sig) = 64),
    add constraint identity_keys_kem_both check ((kem_key is null) = (kem_sig is null));

commit;
