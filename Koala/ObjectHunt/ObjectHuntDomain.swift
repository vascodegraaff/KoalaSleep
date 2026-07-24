import Foundation

extension ObjectHuntTarget: Identifiable {
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .toothbrush: "Toothbrush"
        case .runningFaucet: "Running Faucet"
        case .shoes: "Shoes"
        case .fridge: "Fridge"
        case .keys: "Keys"
        case .mug: "Coffee Mug"
        case .mirror: "Mirror"
        case .waterBottle: "Water Bottle"
        case .dustpan: "Dustpan"
        case .toilet: "Toilet"
        case .book: "Book"
        case .lamp: "Lamp"
        case .tvRemote: "TV Remote"
        case .frontDoor: "Front Door"
        case .stove: "Stove"
        case .lotionBottle: "Lotion Bottle"
        case .soap: "Soap"
        case .plant: "Plant"
        case .plate: "Plate"
        case .towel: "Towel"
        case .backpack: "Backpack"
        case .headphones: "Headphones"
        case .shower: "Shower"
        case .tape: "Tape"
        case .madeBed: "Made Bed"
        }
    }

    var emoji: String {
        switch self {
        case .toothbrush: "🪥"
        case .runningFaucet: "🚰"
        case .shoes: "👟"
        case .fridge: "🧊"
        case .keys: "🔑"
        case .mug: "☕️"
        case .mirror: "🪞"
        case .waterBottle: "💧"
        case .dustpan: "🧹"
        case .toilet: "🚽"
        case .book: "📖"
        case .lamp: "💡"
        case .tvRemote: "📺"
        case .frontDoor: "🚪"
        case .stove: "🍳"
        case .lotionBottle: "🧴"
        case .soap: "🧼"
        case .plant: "🪴"
        case .plate: "🍽️"
        case .towel: "🧺"
        case .backpack: "🎒"
        case .headphones: "🎧"
        case .shower: "🚿"
        case .tape: "🩹"
        case .madeBed: "🛏️"
        }
    }

    /// Plain-language recognition guidance used by VoiceOver and other
    /// nonvisual presentations. Keep this independent from the emoji artwork.
    var accessibilityDescription: String {
        switch self {
        case .toothbrush:
            "A small handled brush used to clean teeth."
        case .runningFaucet:
            "A sink faucet with water visibly running."
        case .shoes:
            "A pair of shoes."
        case .fridge:
            "A refrigerator, usually a tall appliance with one or more doors."
        case .keys:
            "One or more keys, with or without a key ring."
        case .mug:
            "A drinking cup with a handle, such as a coffee mug."
        case .mirror:
            "A reflective mirror."
        case .waterBottle:
            "A reusable or disposable bottle made to hold water."
        case .dustpan:
            "A flat cleaning pan used to collect swept dirt."
        case .toilet:
            "A toilet with a bowl and seat."
        case .book:
            "A printed book with a cover and pages."
        case .lamp:
            "A freestanding or desk lamp."
        case .tvRemote:
            "A handheld remote control for a television."
        case .frontDoor:
            "The main door used to enter or leave your home."
        case .stove:
            "A kitchen cooktop or stove with burners."
        case .lotionBottle:
            "A bottle or pump container used for lotion."
        case .soap:
            "A bar of soap or a liquid soap dispenser."
        case .plant:
            "A living or artificial plant in a pot."
        case .plate:
            "A flat dish used to serve food."
        case .towel:
            "A cloth towel used for drying."
        case .backpack:
            "A bag with shoulder straps worn on the back."
        case .headphones:
            "Headphones or earbuds used for listening to audio."
        case .shower:
            "A shower fixture or enclosed shower area."
        case .tape:
            "A roll or dispenser of adhesive tape."
        case .madeBed:
            "A bed with its sheets or duvet pulled into place and pillows arranged."
        }
    }

    var questPrompt: String {
        switch self {
        case .shoes:
            "Find your shoes"
        case .keys:
            "Find your keys"
        case .frontDoor:
            "Find your front door"
        case .headphones:
            "Find your headphones"
        case .madeBed:
            "Make your bed, then take a photo"
        default:
            "Find a \(displayName.lowercased())"
        }
    }

    var verificationFailureTitle: String {
        self == .madeBed ? "Bed not confirmed" : "Object not found"
    }

    var verificationRetryMessage: String {
        if self == .madeBed {
            return "Koala couldn’t confirm that the bed is made. Keep the whole bed in frame, improve the light, and try again."
        }
        return "Koala couldn’t confirm the \(displayName.lowercased()). Move closer, improve the light, and try again."
    }

    var verificationStatusTitle: String {
        self == .madeBed ? "Bed confirmed" : "Found it"
    }
}
