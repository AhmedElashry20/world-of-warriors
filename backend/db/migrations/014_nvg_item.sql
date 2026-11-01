-- World of Warriors backend, schema 14: night-vision goggles as an item (Wow::NightVision,
-- core/item_catalog.gd), so a character can buy them at a shop and carry them as a supply, moved
-- by the ledger like every other item.

INSERT INTO items (id, weight_kg, max_stack) VALUES ('item.nvg', 0.6, 1)
ON CONFLICT (id) DO NOTHING;
