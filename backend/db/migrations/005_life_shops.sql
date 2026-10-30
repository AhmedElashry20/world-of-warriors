-- World of Warriors backend, schema 5: Life mode's shops.
--
-- A shop is a trader of the world with an account of its own ("shop:<place>"): a purchase is a
-- 'purchase' transaction the game server sends with its own id (the buyer's money to the shop,
-- the goods to the buyer), refused with insufficient_money when the buyer cannot pay. The goods
-- come from the trader's stores (no stock is kept here yet; docs/DECISIONS.md).
INSERT INTO accounts (id) VALUES ('shop:camp'), ('shop:village'), ('shop:oasis')
ON CONFLICT (id) DO NOTHING;
