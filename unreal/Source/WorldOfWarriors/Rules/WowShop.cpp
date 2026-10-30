// World of Warriors: Life mode's shops (see WowShop.h). Standard C++ only.
#include "WowShop.h"

#include <algorithm>

namespace Wow::Shop
{

bool Valid(const Offer& O)
{
	return !O.Id.empty() && !O.Shop.empty() && FindItem(O.Item) != nullptr && O.Count >= 1 && O.Count <= 99 && O.Price > 0;
}

void Hand(Character& C, const Offer& O)
{
	if (Valid(O))
	{
		Needs::AddItem(C, O.Item, O.Count);
	}
}

bool Pending::Add(const std::string& Id, const std::string& Buyer, const Offer& O)
{
	if (Id.empty() || Buyer.empty() || !Valid(O) || Waiting(Buyer) || Orders.count(Id) != 0)
	{
		return false;
	}
	Orders[Id] = Order{Buyer, O.Item, O.Count};
	return true;
}

bool Pending::Waiting(const std::string& Buyer) const
{
	return std::any_of(Orders.begin(), Orders.end(), [&Buyer](const auto& P) { return P.second.Buyer == Buyer; });
}

bool Pending::Settle(const std::string& Id, bool bApplied, Order& Out)
{
	const auto It = Orders.find(Id);
	if (It == Orders.end())
	{
		return false;
	}
	Out = It->second;
	Orders.erase(It);
	return bApplied;
}

} // namespace Wow::Shop
