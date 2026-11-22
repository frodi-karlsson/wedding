-- Guests choose drinks on arrival, so the RSVP no longer records it.
ALTER TABLE guests DROP COLUMN alcohol_free;
