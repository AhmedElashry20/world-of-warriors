class_name Billing
extends RefCounted
## Buying gold with real money: the interface only. Nothing is connected (the owner, Dec 17: the
## store first, no real payment yet), so available() is false and every purchase is refused; the
## store shows the gold packs as coming soon.
##
## When a store's billing is added, it goes behind these three calls and nothing else changes:
## the purchase's order id is checked by the store's own servers, then Shop.add_gold(state, sku,
## order_id) credits it once (a repeated order id never pays twice).


## Whether real purchases can be made on this device.
static func available() -> bool:
	return false


## Starts buying gold pack `sku`. Always {"ok": false, "why": "billing.unavailable"} for now.
static func buy(sku: String) -> Dictionary:
	return {"ok": false, "why": "billing.unavailable", "sku": sku}


## The price of `sku` as the store shows it ("" while nothing is connected).
static func price_text(_sku: String) -> String:
	return ""
