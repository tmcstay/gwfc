-- Add superuser enum value.

ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'superuser';
