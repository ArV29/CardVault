import Foundation

/// Guesses a category from the merchant text with keyword rules. Your own overrides win.
enum Categorizer {
    private static let rules: [(SpendCategory, [String])] = [
        (.payment, ["payment received", "bbps", "thank you for payment", "autopay", "neft payment", "upi payment received", "card payment"]),
        (.fuel, ["bpcl", "hpcl", "iocl", "indian oil", "bharat petroleum", "hindustan petroleum", "shell", "petrol", "fuel", "nayara", "jio-bp", "jio bp"]),
        (.food, ["swiggy", "zomato", "eatsure", "domino", "pizza", "mcdonald", "kfc", "burger", "starbucks", "cafe", "restaurant", "haldiram", "chaayos", "blinkit cafe", "dining"]),
        (.groceries, ["bigbasket", "big basket", "blinkit", "zepto", "instamart", "dmart", "d-mart", "reliance fresh", "more retail", "spencer", "nature's basket", "jiomart", "grocer", "supermarket"]),
        (.travel, ["uber", "ola ", "olacabs", "rapido", "irctc", "indigo", "air india", "vistara", "akasa", "spicejet", "makemytrip", "goibibo", "ixigo", "cleartrip", "yatra", "redbus", "airbnb", "booking.com", "agoda", "oyo", "taj ", "marriott", "hotel", "metro", "fastag"]),
        (.shopping, ["amazon", "flipkart", "myntra", "ajio", "nykaa", "meesho", "tata cliq", "croma", "reliance digital", "decathlon", "ikea", "apple", "lifestyle", "westside", "zara", "h&m", "uniqlo", "pantaloons", "shoppers stop"]),
        (.bills, ["airtel", "jio", "vodafone", " vi ", "bsnl", "electricity", "bescom", "tata power", "adani", "msedcl", "water", "gas", "broadband", "act fibernet", "tata play", "recharge", "insurance", "lic"]),
        (.entertainment, ["netflix", "prime video", "hotstar", "jiocinema", "spotify", "youtube", "bookmyshow", "pvr", "inox", "steam", "playstation", "xbox", "apple.com/bill", "zee5", "sonyliv"]),
        (.health, ["apollo", "pharmeasy", "netmeds", "1mg", "tata 1mg", "medplus", "hospital", "clinic", "pharmacy", "diagnostic", "practo", "cult.fit", "cultfit"]),
        (.education, ["udemy", "coursera", "byju", "unacademy", "school", "college", "university", "tuition"]),
        (.emi, ["emi", "loan"]),
        (.cash, ["atm", "cash withdrawal", "cash advance"]),
    ]

    static func category(for merchant: String) -> SpendCategory {
        let text = " " + merchant.lowercased() + " "
        for (category, keywords) in rules where keywords.contains(where: { text.contains($0) }) {
            return category
        }
        return .other
    }
}
