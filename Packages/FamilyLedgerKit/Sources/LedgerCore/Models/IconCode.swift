/// The icons a wallet or category can have. The raw value is what Firestore stores, so every app can
/// draw it with its own image set; no platform's image name is ever stored.
///
/// Once the app has real users, only add cases: never rename or remove one.
///
/// Models keep the raw `String`, not this type: a code added by a newer app must survive being read
/// and saved by this one.
public enum IconCode: String, CaseIterable, Sendable {
    case food
    case coffee
    case cart
    case bag
    case car
    case fuel
    case bus
    case airplane
    case house
    case electricity
    case water
    case wifi
    case phone
    case tv
    case game
    case movie
    case book
    case graduation
    case medical
    case heart
    case pet
    case running
    case clothes
    case scissors
    case gift
    case cash
    case card
    case chart
    case briefcase
    case people
    case tools
    case sofa
    case document
    case other
    case plus
    case wallet
    case bank
    case coin
}
