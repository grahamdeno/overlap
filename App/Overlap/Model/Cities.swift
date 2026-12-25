import Foundation

struct City: Hashable, Identifiable {
    let name: String
    let timeZoneID: String
    var id: String { name + "|" + timeZoneID }
    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

/// Offline city and zone lookup. Common US, European, Middle East and Pacific locations first,
/// then every city in the system's time zone list.
enum Cities {
    static let common: [(String, String)] = [
        // Eastern
        ("Wilmington", "America/New_York"), ("Washington DC", "America/New_York"), ("Arlington", "America/New_York"),
        ("Alexandria", "America/New_York"), ("Fort Bragg", "America/New_York"), ("Fayetteville", "America/New_York"),
        ("Norfolk", "America/New_York"), ("Raleigh", "America/New_York"), ("Charlotte", "America/New_York"),
        ("Atlanta", "America/New_York"), ("Boston", "America/New_York"), ("New York", "America/New_York"),
        ("Philadelphia", "America/New_York"), ("Pittsburgh", "America/New_York"), ("Baltimore", "America/New_York"),
        ("Miami", "America/New_York"), ("Tampa", "America/New_York"), ("Orlando", "America/New_York"),
        ("Columbus", "America/New_York"), ("Fort Gordon", "America/New_York"), ("Augusta", "America/New_York"),
        ("Columbia SC", "America/New_York"), ("Jacksonville", "America/New_York"), ("Detroit", "America/Detroit"),
        // Central
        ("Chicago", "America/Chicago"), ("Dallas", "America/Chicago"), ("Houston", "America/Chicago"),
        ("Austin", "America/Chicago"), ("San Antonio", "America/Chicago"), ("Huntsville", "America/Chicago"),
        ("Killeen", "America/Chicago"), ("Fort Hood", "America/Chicago"), ("Fort Leavenworth", "America/Chicago"),
        ("Kansas City", "America/Chicago"), ("St. Louis", "America/Chicago"), ("Nashville", "America/Chicago"),
        ("New Orleans", "America/Chicago"), ("Minneapolis", "America/Chicago"), ("Oklahoma City", "America/Chicago"),
        ("Omaha", "America/Chicago"), ("Fort Rucker", "America/Chicago"), ("Fort Campbell", "America/Chicago"),
        // Mountain
        ("Denver", "America/Denver"), ("Colorado Springs", "America/Denver"), ("Salt Lake City", "America/Denver"),
        ("Albuquerque", "America/Denver"), ("El Paso", "America/Denver"), ("Fort Bliss", "America/Denver"),
        ("Boise", "America/Boise"), ("Phoenix", "America/Phoenix"), ("Tucson", "America/Phoenix"),
        // Pacific
        ("Seattle", "America/Los_Angeles"), ("Tacoma", "America/Los_Angeles"), ("Portland", "America/Los_Angeles"),
        ("San Francisco", "America/Los_Angeles"), ("San Jose", "America/Los_Angeles"), ("Los Angeles", "America/Los_Angeles"),
        ("San Diego", "America/Los_Angeles"), ("Sacramento", "America/Los_Angeles"), ("Las Vegas", "America/Los_Angeles"),
        ("Monterey", "America/Los_Angeles"),
        // Alaska and Hawaii
        ("Anchorage", "America/Anchorage"), ("Fairbanks", "America/Anchorage"), ("Juneau", "America/Juneau"),
        ("Honolulu", "Pacific/Honolulu"),
        // Europe
        ("London", "Europe/London"), ("Dublin", "Europe/Dublin"), ("Lisbon", "Europe/Lisbon"), ("Paris", "Europe/Paris"),
        ("Brussels", "Europe/Brussels"), ("Mons", "Europe/Brussels"), ("Amsterdam", "Europe/Amsterdam"),
        ("Berlin", "Europe/Berlin"), ("Stuttgart", "Europe/Berlin"), ("Wiesbaden", "Europe/Berlin"),
        ("Kaiserslautern", "Europe/Berlin"), ("Ramstein", "Europe/Berlin"), ("Grafenwoehr", "Europe/Berlin"),
        ("Vilseck", "Europe/Berlin"), ("Frankfurt", "Europe/Berlin"), ("Munich", "Europe/Berlin"),
        ("Vicenza", "Europe/Rome"), ("Naples", "Europe/Rome"), ("Rome", "Europe/Rome"), ("Madrid", "Europe/Madrid"),
        ("Rota", "Europe/Madrid"), ("Warsaw", "Europe/Warsaw"), ("Poznan", "Europe/Warsaw"), ("Vilnius", "Europe/Vilnius"),
        ("Riga", "Europe/Riga"), ("Tallinn", "Europe/Tallinn"), ("Bucharest", "Europe/Bucharest"),
        ("Sofia", "Europe/Sofia"), ("Athens", "Europe/Athens"), ("Helsinki", "Europe/Helsinki"),
        ("Stockholm", "Europe/Stockholm"), ("Oslo", "Europe/Oslo"), ("Copenhagen", "Europe/Copenhagen"),
        ("Zurich", "Europe/Zurich"), ("Vienna", "Europe/Vienna"), ("Prague", "Europe/Prague"), ("Kyiv", "Europe/Kyiv"),
        ("Istanbul", "Europe/Istanbul"),
        // Middle East and Africa
        ("Kuwait City", "Asia/Kuwait"), ("Camp Arifjan", "Asia/Kuwait"), ("Doha", "Asia/Qatar"),
        ("Al Udeid", "Asia/Qatar"), ("Bahrain", "Asia/Bahrain"), ("Manama", "Asia/Bahrain"), ("Riyadh", "Asia/Riyadh"),
        ("Dubai", "Asia/Dubai"), ("Abu Dhabi", "Asia/Dubai"), ("Baghdad", "Asia/Baghdad"), ("Amman", "Asia/Amman"),
        ("Tel Aviv", "Asia/Jerusalem"), ("Cairo", "Africa/Cairo"), ("Djibouti", "Africa/Djibouti"),
        ("Nairobi", "Africa/Nairobi"), ("Johannesburg", "Africa/Johannesburg"),
        // Asia and Pacific
        ("Seoul", "Asia/Seoul"), ("Pyeongtaek", "Asia/Seoul"), ("Camp Humphreys", "Asia/Seoul"), ("Tokyo", "Asia/Tokyo"),
        ("Okinawa", "Asia/Tokyo"), ("Yokosuka", "Asia/Tokyo"), ("Guam", "Pacific/Guam"), ("Manila", "Asia/Manila"),
        ("Singapore", "Asia/Singapore"), ("Hong Kong", "Asia/Hong_Kong"), ("Taipei", "Asia/Taipei"),
        ("Beijing", "Asia/Shanghai"), ("Shanghai", "Asia/Shanghai"), ("Bengaluru", "Asia/Kolkata"),
        ("Bangalore", "Asia/Kolkata"), ("Hyderabad", "Asia/Kolkata"), ("Mumbai", "Asia/Kolkata"), ("Delhi", "Asia/Kolkata"),
        ("Sydney", "Australia/Sydney"), ("Melbourne", "Australia/Melbourne"), ("Darwin", "Australia/Darwin"),
        ("Perth", "Australia/Perth"), ("Auckland", "Pacific/Auckland"),
    ]

    /// More large cities. Kept apart from `common`, whose first city per zone also names that zone elsewhere.
    /// Where two well-known places share a name, each says which one it is, so neither is picked by accident.
    static let more: [(String, String)] = [
        ("Cleveland", "America/New_York"), ("Cincinnati", "America/New_York"), ("Buffalo", "America/New_York"),
        ("Rochester, New York", "America/New_York"), ("Albany", "America/New_York"),
        ("Syracuse", "America/New_York"), ("Hartford", "America/New_York"), ("Providence", "America/New_York"),
        ("Newark", "America/New_York"), ("Richmond, Virginia", "America/New_York"), ("Virginia Beach", "America/New_York"),
        ("Greensboro", "America/New_York"), ("Durham, North Carolina", "America/New_York"), ("Savannah", "America/New_York"),
        ("Charleston", "America/New_York"), ("Greenville", "America/New_York"), ("Knoxville", "America/New_York"),
        ("Akron", "America/New_York"), ("Dayton", "America/New_York"), ("Toledo, Ohio", "America/New_York"),
        ("Fort Lauderdale", "America/New_York"), ("West Palm Beach", "America/New_York"),
        ("Fort Myers", "America/New_York"), ("St. Petersburg, Florida", "America/New_York"),
        ("Saint Petersburg, Florida", "America/New_York"),
        ("Cambridge, Massachusetts", "America/New_York"), ("Worcester, Massachusetts", "America/New_York"),
        ("Portland, Maine", "America/New_York"), ("Burlington", "America/New_York"),
        ("Springfield, Massachusetts", "America/New_York"), ("Fort Eisenhower", "America/New_York"),
        ("Fort Drum", "America/New_York"), ("Fort Stewart", "America/New_York"),
        ("Fort Belvoir", "America/New_York"), ("Fort Meade", "America/New_York"), ("Fort Knox", "America/New_York"),
        ("Milwaukee", "America/Chicago"), ("Madison", "America/Chicago"), ("Memphis", "America/Chicago"),
        ("Birmingham, Alabama", "America/Chicago"), ("Montgomery", "America/Chicago"), ("Mobile", "America/Chicago"),
        ("Des Moines", "America/Chicago"), ("Tulsa", "America/Chicago"), ("Little Rock", "America/Chicago"),
        ("Baton Rouge", "America/Chicago"), ("Shreveport", "America/Chicago"), ("Fort Worth", "America/Chicago"),
        ("Corpus Christi", "America/Chicago"), ("Lubbock", "America/Chicago"), ("Wichita", "America/Chicago"),
        ("Topeka", "America/Chicago"), ("Sioux Falls", "America/Chicago"), ("Fargo", "America/Chicago"),
        ("St. Paul", "America/Chicago"), ("Green Bay", "America/Chicago"),
        ("Springfield, Missouri", "America/Chicago"), ("Springfield, Illinois", "America/Chicago"),
        ("Jackson, Mississippi", "America/Chicago"), ("Pensacola", "America/Chicago"), ("Fort Riley", "America/Chicago"),
        ("Fort Johnson", "America/Chicago"), ("Fort Novosel", "America/Chicago"),
        ("Fort Cavazos", "America/Chicago"), ("Fort Sill", "America/Chicago"),
        ("Fort Carson", "America/Denver"), ("Billings", "America/Denver"), ("Cheyenne", "America/Denver"),
        ("Santa Fe", "America/Denver"), ("Provo", "America/Denver"), ("Boulder", "America/Denver"),
        ("Scottsdale", "America/Phoenix"), ("Mesa", "America/Phoenix"), ("Tempe", "America/Phoenix"),
        ("Fort Huachuca", "America/Phoenix"),
        ("Spokane", "America/Los_Angeles"), ("Bellevue", "America/Los_Angeles"), ("Redmond", "America/Los_Angeles"),
        ("Oakland", "America/Los_Angeles"), ("Fresno", "America/Los_Angeles"), ("Long Beach", "America/Los_Angeles"),
        ("Palo Alto", "America/Los_Angeles"), ("Santa Barbara", "America/Los_Angeles"),
        ("Reno", "America/Los_Angeles"), ("Eugene", "America/Los_Angeles"), ("Fort Irwin", "America/Los_Angeles"),
        ("Ottawa", "America/Toronto"), ("Quebec City", "America/Toronto"), ("Hamilton, Ontario", "America/Toronto"),
        ("Mississauga", "America/Toronto"), ("Waterloo, Ontario", "America/Toronto"),
        ("Calgary", "America/Edmonton"),
        ("Victoria, British Columbia", "America/Vancouver"),
        ("Saskatoon", "America/Regina"),
        ("Guadalajara", "America/Mexico_City"), ("Puebla", "America/Mexico_City"), ("Leon, Mexico", "America/Mexico_City"),
        ("Rio de Janeiro", "America/Sao_Paulo"), ("Brasilia", "America/Sao_Paulo"),
        ("Belo Horizonte", "America/Sao_Paulo"), ("Curitiba", "America/Sao_Paulo"),
        ("Porto Alegre", "America/Sao_Paulo"), ("Florianopolis", "America/Sao_Paulo"),
        ("Medellin", "America/Bogota"),
        ("Birmingham, UK", "Europe/London"), ("Manchester", "Europe/London"), ("Leeds", "Europe/London"),
        ("Liverpool", "Europe/London"), ("Bristol", "Europe/London"), ("Sheffield", "Europe/London"),
        ("Edinburgh", "Europe/London"), ("Glasgow", "Europe/London"), ("Cardiff", "Europe/London"),
        ("Cambridge, UK", "Europe/London"), ("Oxford", "Europe/London"), ("Newcastle, UK", "Europe/London"),
        ("Nottingham", "Europe/London"),
        ("Cork", "Europe/Dublin"), ("Galway", "Europe/Dublin"),
        ("Porto", "Europe/Lisbon"),
        ("Lyon", "Europe/Paris"), ("Marseille", "Europe/Paris"), ("Toulouse", "Europe/Paris"),
        ("Nice", "Europe/Paris"), ("Bordeaux", "Europe/Paris"), ("Lille", "Europe/Paris"),
        ("Nantes", "Europe/Paris"), ("Strasbourg", "Europe/Paris"),
        ("Antwerp", "Europe/Brussels"), ("Ghent", "Europe/Brussels"),
        ("Rotterdam", "Europe/Amsterdam"), ("The Hague", "Europe/Amsterdam"), ("Eindhoven", "Europe/Amsterdam"),
        ("Utrecht", "Europe/Amsterdam"),
        ("Hamburg", "Europe/Berlin"), ("Cologne", "Europe/Berlin"), ("Dusseldorf", "Europe/Berlin"),
        ("Leipzig", "Europe/Berlin"), ("Dresden", "Europe/Berlin"), ("Nuremberg", "Europe/Berlin"),
        ("Hanover", "Europe/Berlin"), ("Bremen", "Europe/Berlin"), ("Ansbach", "Europe/Berlin"),
        ("Landstuhl", "Europe/Berlin"),
        ("Geneva", "Europe/Zurich"), ("Basel", "Europe/Zurich"), ("Lausanne", "Europe/Zurich"),
        ("Bern", "Europe/Zurich"),
        ("Milan", "Europe/Rome"), ("Turin", "Europe/Rome"), ("Florence", "Europe/Rome"), ("Bologna", "Europe/Rome"),
        ("Venice", "Europe/Rome"), ("Aviano", "Europe/Rome"),
        ("Barcelona", "Europe/Madrid"), ("Valencia, Spain", "Europe/Madrid"), ("Seville", "Europe/Madrid"),
        ("Malaga", "Europe/Madrid"), ("Bilbao", "Europe/Madrid"),
        ("Krakow", "Europe/Warsaw"), ("Wroclaw", "Europe/Warsaw"), ("Gdansk", "Europe/Warsaw"),
        ("Lodz", "Europe/Warsaw"), ("Katowice", "Europe/Warsaw"), ("Rzeszow", "Europe/Warsaw"),
        ("Brno", "Europe/Prague"),
        ("Gothenburg", "Europe/Stockholm"), ("Malmo", "Europe/Stockholm"),
        ("Aarhus", "Europe/Copenhagen"),
        ("Bergen", "Europe/Oslo"),
        ("Tampere", "Europe/Helsinki"),
        ("Cluj-Napoca", "Europe/Bucharest"),
        ("Thessaloniki", "Europe/Athens"),
        ("Lviv", "Europe/Kyiv"), ("Odesa", "Europe/Kyiv"),
        ("Ankara", "Europe/Istanbul"), ("Izmir", "Europe/Istanbul"),
        ("Saint Petersburg, Russia", "Europe/Moscow"), ("St. Petersburg, Russia", "Europe/Moscow"),
        ("Haifa", "Asia/Jerusalem"),
        ("Jeddah", "Asia/Riyadh"), ("Dammam", "Asia/Riyadh"),
        ("Sharjah", "Asia/Dubai"),
        ("Chennai", "Asia/Kolkata"), ("Pune", "Asia/Kolkata"), ("Ahmedabad", "Asia/Kolkata"),
        ("New Delhi", "Asia/Kolkata"), ("Gurgaon", "Asia/Kolkata"), ("Gurugram", "Asia/Kolkata"),
        ("Noida", "Asia/Kolkata"), ("Jaipur", "Asia/Kolkata"), ("Kochi", "Asia/Kolkata"),
        ("Coimbatore", "Asia/Kolkata"), ("Chandigarh", "Asia/Kolkata"), ("Indore", "Asia/Kolkata"),
        ("Lucknow", "Asia/Kolkata"),
        ("Lahore", "Asia/Karachi"), ("Islamabad", "Asia/Karachi"),
        ("Shenzhen", "Asia/Shanghai"), ("Guangzhou", "Asia/Shanghai"), ("Chengdu", "Asia/Shanghai"),
        ("Hangzhou", "Asia/Shanghai"), ("Nanjing", "Asia/Shanghai"), ("Wuhan", "Asia/Shanghai"),
        ("Suzhou", "Asia/Shanghai"), ("Tianjin", "Asia/Shanghai"), ("Xian", "Asia/Shanghai"),
        ("Osaka", "Asia/Tokyo"), ("Kyoto", "Asia/Tokyo"), ("Nagoya", "Asia/Tokyo"), ("Fukuoka", "Asia/Tokyo"),
        ("Sapporo", "Asia/Tokyo"), ("Yokohama", "Asia/Tokyo"), ("Kobe", "Asia/Tokyo"), ("Misawa", "Asia/Tokyo"),
        ("Iwakuni", "Asia/Tokyo"),
        ("Busan", "Asia/Seoul"), ("Incheon", "Asia/Seoul"), ("Daegu", "Asia/Seoul"), ("Osan", "Asia/Seoul"),
        ("Ho Chi Minh City", "Asia/Ho_Chi_Minh"), ("Hanoi", "Asia/Ho_Chi_Minh"), ("Da Nang", "Asia/Ho_Chi_Minh"),
        ("Chiang Mai", "Asia/Bangkok"),
        ("Bandung", "Asia/Jakarta"), ("Surabaya", "Asia/Jakarta"),
        ("Bali", "Asia/Makassar"),
        ("Penang", "Asia/Kuala_Lumpur"),
        ("Cebu", "Asia/Manila"), ("Quezon City", "Asia/Manila"),
        ("Canberra", "Australia/Sydney"), ("Newcastle, Australia", "Australia/Sydney"),
        ("Wollongong", "Australia/Sydney"),
        ("Geelong", "Australia/Melbourne"),
        ("Gold Coast", "Australia/Brisbane"), ("Cairns", "Australia/Brisbane"),
        ("Wellington", "Pacific/Auckland"), ("Christchurch", "Pacific/Auckland"),
        ("Hamilton, New Zealand", "Pacific/Auckland"),
        ("Cape Town", "Africa/Johannesburg"), ("Durban", "Africa/Johannesburg"), ("Pretoria", "Africa/Johannesburg"),
        ("Abuja", "Africa/Lagos"),
        ("Rabat", "Africa/Casablanca"), ("Marrakesh", "Africa/Casablanca"),
        ("Mombasa", "Africa/Nairobi"),
    ]

    /// Countries and US states people type instead of a city. One on several clocks is listed once per clock
    /// ("Texas (Central)"), never guessed.
    static let regions: [(String, String)] = [
        ("England", "Europe/London"), ("Scotland", "Europe/London"), ("Wales", "Europe/London"),
        ("Northern Ireland", "Europe/London"), ("United Kingdom", "Europe/London"),
        ("Ireland", "Europe/Dublin"),
        ("France", "Europe/Paris"),
        ("Germany", "Europe/Berlin"),
        ("Italy", "Europe/Rome"),
        ("Belgium", "Europe/Brussels"),
        ("Netherlands", "Europe/Amsterdam"),
        ("Switzerland", "Europe/Zurich"),
        ("Austria", "Europe/Vienna"),
        ("Poland", "Europe/Warsaw"),
        ("Czech Republic", "Europe/Prague"), ("Czechia", "Europe/Prague"),
        ("Slovakia", "Europe/Bratislava"),
        ("Hungary", "Europe/Budapest"),
        ("Sweden", "Europe/Stockholm"),
        ("Norway", "Europe/Oslo"),
        ("Denmark", "Europe/Copenhagen"),
        ("Finland", "Europe/Helsinki"),
        ("Iceland", "Atlantic/Reykjavik"),
        ("Lithuania", "Europe/Vilnius"),
        ("Latvia", "Europe/Riga"),
        ("Estonia", "Europe/Tallinn"),
        ("Romania", "Europe/Bucharest"),
        ("Bulgaria", "Europe/Sofia"),
        ("Greece", "Europe/Athens"),
        ("Serbia", "Europe/Belgrade"),
        ("Croatia", "Europe/Zagreb"),
        ("Slovenia", "Europe/Ljubljana"),
        ("Ukraine", "Europe/Kyiv"),
        ("Turkey", "Europe/Istanbul"),
        ("Israel", "Asia/Jerusalem"),
        ("Jordan", "Asia/Amman"),
        ("Lebanon", "Asia/Beirut"),
        ("Iraq", "Asia/Baghdad"),
        ("Kuwait", "Asia/Kuwait"),
        ("Saudi Arabia", "Asia/Riyadh"),
        ("Qatar", "Asia/Qatar"),
        ("United Arab Emirates", "Asia/Dubai"), ("UAE", "Asia/Dubai"), ("Oman", "Asia/Dubai"),
        ("Georgia (country)", "Asia/Tbilisi"),
        ("Pakistan", "Asia/Karachi"),
        ("India", "Asia/Kolkata"),
        ("Bangladesh", "Asia/Dhaka"),
        ("Sri Lanka", "Asia/Colombo"),
        ("Nepal", "Asia/Kathmandu"),
        ("Thailand", "Asia/Bangkok"),
        ("Vietnam", "Asia/Ho_Chi_Minh"),
        ("Malaysia", "Asia/Kuala_Lumpur"),
        ("Philippines", "Asia/Manila"),
        ("China", "Asia/Shanghai"),
        ("Taiwan", "Asia/Taipei"),
        ("Japan", "Asia/Tokyo"),
        ("South Korea", "Asia/Seoul"), ("Korea", "Asia/Seoul"),
        ("New Zealand", "Pacific/Auckland"),
        ("Egypt", "Africa/Cairo"),
        ("Nigeria", "Africa/Lagos"),
        ("Ghana", "Africa/Accra"),
        ("Kenya", "Africa/Nairobi"),
        ("South Africa", "Africa/Johannesburg"),
        ("Morocco", "Africa/Casablanca"),
        ("Argentina", "America/Argentina/Buenos_Aires"),
        ("Colombia", "America/Bogota"),
        ("Peru", "America/Lima"),
        ("Costa Rica", "America/Costa_Rica"),
        ("Panama", "America/Panama"),
        ("Puerto Rico", "America/Puerto_Rico"),
        ("Connecticut", "America/New_York"), ("Delaware", "America/New_York"),
        ("Georgia (US state)", "America/New_York"), ("Maine", "America/New_York"), ("Maryland", "America/New_York"),
        ("Massachusetts", "America/New_York"), ("New Hampshire", "America/New_York"),
        ("New Jersey", "America/New_York"), ("New York State", "America/New_York"),
        ("North Carolina", "America/New_York"), ("Ohio", "America/New_York"), ("Pennsylvania", "America/New_York"),
        ("Rhode Island", "America/New_York"), ("South Carolina", "America/New_York"),
        ("Vermont", "America/New_York"), ("Virginia", "America/New_York"), ("West Virginia", "America/New_York"),
        ("Alabama", "America/Chicago"), ("Arkansas", "America/Chicago"), ("Illinois", "America/Chicago"),
        ("Iowa", "America/Chicago"), ("Louisiana", "America/Chicago"), ("Minnesota", "America/Chicago"),
        ("Mississippi", "America/Chicago"), ("Missouri", "America/Chicago"), ("Oklahoma", "America/Chicago"),
        ("Wisconsin", "America/Chicago"),
        ("Colorado", "America/Denver"), ("Montana", "America/Denver"), ("New Mexico", "America/Denver"),
        ("Utah", "America/Denver"), ("Wyoming", "America/Denver"),
        ("Arizona", "America/Phoenix"),
        ("California", "America/Los_Angeles"), ("Nevada", "America/Los_Angeles"),
        ("Washington State", "America/Los_Angeles"),
        ("Florida (Eastern)", "America/New_York"), ("Indiana (Eastern)", "America/New_York"),
        ("Kentucky (Eastern)", "America/New_York"), ("Michigan (Eastern)", "America/New_York"),
        ("Tennessee (Eastern)", "America/New_York"),
        ("Florida (Central)", "America/Chicago"), ("Indiana (Central)", "America/Chicago"),
        ("Kansas (Central)", "America/Chicago"), ("Kentucky (Central)", "America/Chicago"),
        ("Michigan (Central)", "America/Chicago"), ("Nebraska (Central)", "America/Chicago"),
        ("North Dakota (Central)", "America/Chicago"), ("South Dakota (Central)", "America/Chicago"),
        ("Tennessee (Central)", "America/Chicago"), ("Texas (Central)", "America/Chicago"),
        ("Idaho (Mountain)", "America/Denver"), ("Kansas (Mountain)", "America/Denver"),
        ("Nebraska (Mountain)", "America/Denver"), ("North Dakota (Mountain)", "America/Denver"),
        ("Oregon (Mountain)", "America/Denver"), ("South Dakota (Mountain)", "America/Denver"),
        ("Texas (Mountain)", "America/Denver"),
        ("Idaho (Pacific)", "America/Los_Angeles"), ("Oregon (Pacific)", "America/Los_Angeles"),
        ("Canada (Newfoundland)", "America/St_Johns"),
        ("Canada (Atlantic)", "America/Halifax"),
        ("Canada (Eastern)", "America/Toronto"),
        ("Canada (Central)", "America/Winnipeg"),
        ("Canada (Mountain)", "America/Edmonton"),
        ("Canada (Pacific)", "America/Vancouver"),
        ("Mexico (Central)", "America/Mexico_City"),
        ("Mexico (Sonora)", "America/Hermosillo"),
        ("Mexico (Baja California)", "America/Tijuana"),
        ("Brazil (Brasilia time)", "America/Sao_Paulo"),
        ("Brazil (Amazon time)", "America/Manaus"),
        ("Australia (New South Wales)", "Australia/Sydney"), ("Australia (ACT)", "Australia/Sydney"),
        ("Australia (Victoria)", "Australia/Melbourne"),
        ("Australia (Queensland)", "Australia/Brisbane"),
        ("Australia (South)", "Australia/Adelaide"),
        ("Australia (Northern Territory)", "Australia/Darwin"),
        ("Australia (Western)", "Australia/Perth"),
        ("Indonesia (Western)", "Asia/Jakarta"),
        ("Indonesia (Central)", "Asia/Makassar"),
        ("Indonesia (Eastern)", "Asia/Jayapura"),
        ("Russia (Moscow time)", "Europe/Moscow"),
        ("Russia (Yekaterinburg time)", "Asia/Yekaterinburg"),
        ("Russia (Vladivostok time)", "Asia/Vladivostok"),
        ("Spain (mainland)", "Europe/Madrid"),
        ("Spain (Canary Islands)", "Atlantic/Canary"),
        ("Portugal (mainland)", "Europe/Lisbon"),
        ("Portugal (Azores)", "Atlantic/Azores"),
        ("Chile (mainland)", "America/Santiago"),
    ]

    /// Zone names and abbreviations people type.
    static let codes: [String: (String, String)] = [
        "et": ("Eastern Time", "America/New_York"), "est": ("Eastern Time", "America/New_York"),
        "edt": ("Eastern Time", "America/New_York"), "eastern": ("Eastern Time", "America/New_York"),
        "ct": ("Central Time", "America/Chicago"), "cst": ("Central Time", "America/Chicago"),
        "cdt": ("Central Time", "America/Chicago"), "central": ("Central Time", "America/Chicago"),
        "mt": ("Mountain Time", "America/Denver"), "mst": ("Mountain Time", "America/Denver"),
        "mdt": ("Mountain Time", "America/Denver"), "mountain": ("Mountain Time", "America/Denver"),
        "pt": ("Pacific Time", "America/Los_Angeles"), "pst": ("Pacific Time", "America/Los_Angeles"),
        "pdt": ("Pacific Time", "America/Los_Angeles"), "pacific": ("Pacific Time", "America/Los_Angeles"),
        "akst": ("Alaska Time", "America/Anchorage"), "alaska": ("Alaska Time", "America/Anchorage"),
        "hst": ("Hawaii Time", "Pacific/Honolulu"), "hawaii": ("Hawaii Time", "Pacific/Honolulu"),
        "utc": ("UTC", "UTC"), "gmt": ("UTC", "UTC"), "zulu": ("UTC", "UTC"), "z": ("UTC", "UTC"),
        "cet": ("Central European Time", "Europe/Berlin"), "cest": ("Central European Time", "Europe/Berlin"),
        "kst": ("Korea Time", "Asia/Seoul"), "jst": ("Japan Time", "Asia/Tokyo"),
        "ist": ("India Time", "Asia/Kolkata"), "uk": ("London", "Europe/London"),
    ]

    static let all: [City] = {
        var seen = Set<String>()
        var out: [City] = []
        for (name, tz) in common where TimeZone(identifier: tz) != nil {
            if seen.insert(name.lowercased()).inserted { out.append(City(name: name, timeZoneID: tz)) }
        }
        for id in TimeZone.knownTimeZoneIdentifiers {
            let parts = id.split(separator: "/")
            guard parts.count >= 2, let last = parts.last else { continue }
            if id.hasPrefix("Etc/") || id.hasPrefix("SystemV") { continue }
            let name = last.replacingOccurrences(of: "_", with: " ")
            if seen.insert(name.lowercased()).inserted { out.append(City(name: name, timeZoneID: id)) }
        }
        for (name, tz) in more + regions where TimeZone(identifier: tz) != nil {
            if seen.insert(name.lowercased()).inserted { out.append(City(name: name, timeZoneID: tz)) }
        }
        return out
    }()

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// An exact city or zone match for typed text.
    static func match(_ text: String) -> City? {
        let key = normalize(text)
        guard !key.isEmpty else { return nil }
        if let code = codes[key] { return City(name: code.0, timeZoneID: code.1) }
        return all.first { normalize($0.name) == key }
    }

    static func search(_ text: String, limit: Int = 8) -> [City] {
        let key = normalize(text)
        guard !key.isEmpty else { return [] }
        var results: [City] = []
        if let code = codes[key] { results.append(City(name: code.0, timeZoneID: code.1)) }
        // The full name leads, so "India" isn't listed under "Indianapolis".
        let exact = all.filter { normalize($0.name) == key }
        let prefix = exact + all.filter { normalize($0.name) != key && normalize($0.name).hasPrefix(key) }
        let contains = all.filter { !normalize($0.name).hasPrefix(key) && normalize($0.name).contains(key) }
        for c in prefix + contains where !results.contains(c) {
            results.append(c)
            if results.count >= limit { break }
        }
        return results
    }

    /// What Save should do with the text in a person's place field.
    enum Entry: Equatable {
        /// The text is still the saved place, however it was named ("Central time", "Stuttgart").
        case unchanged
        /// The text names exactly one known place.
        case place(City)
        /// Nothing typed.
        case empty
        /// Some places are close, but the text isn't the full name of one: the person picks.
        case pick
        /// Nothing like it is known.
        case noMatch
    }

    /// Reads the place field. The saved place is compared first, because it can be a name the list doesn't have.
    /// `guess` is text Overlap filled in itself; it is never taken without a tap.
    static func entry(_ text: String, savedCity: String, isPlaced: Bool, guess: String? = nil) -> Entry {
        let key = normalize(text)
        if key.isEmpty { return .empty }
        if isPlaced, key == normalize(savedCity) { return .unchanged }
        if let guess, key == normalize(guess) { return search(text).isEmpty ? .noMatch : .pick }
        if let city = match(text) { return .place(city) }
        return search(text).isEmpty ? .noMatch : .pick
    }

    /// A readable name for a zone: the first common city that uses it, else its own city part.
    static func displayName(for timeZoneID: String) -> String {
        if timeZoneID == "UTC" || timeZoneID == "GMT" { return "UTC" }
        if let c = common.first(where: { $0.1 == timeZoneID }) { return c.0 }
        let last = timeZoneID.split(separator: "/").last.map(String.init) ?? timeZoneID
        return last.replacingOccurrences(of: "_", with: " ")
    }
}
