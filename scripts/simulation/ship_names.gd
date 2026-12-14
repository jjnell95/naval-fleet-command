extends RefCounted
## Historical names for original game fleets. This is a naming pool across
## the life of each class, not a list of ships available on a specific date.
## Only apply it when creating new rows or when the author asks for a rename.
## Each block holds a prefix, first number, names and optional number step.

const POOL := {
	"uscg_wagb_polar_star": [["WAGB", 10, ["Polar Star"]]],
	"uscg_wagb_healy": [["WAGB", 20, ["Healy"]]],
	"uscg_wagb_storis": [["WAGB", 21, ["Storis"]]],
	"cw90_polar": [["WAGB", 10, ["Polar Star", "Polar Sea"]]],
	"us_agor_atlantis": [["AGOR", 25, ["Atlantis"]]],
	"us_hov_alvin": [["", 0, ["Alvin"]]],
	"cw90_pigeon": [["ASR", 21, ["Pigeon", "Ortolan"]]],
	"cw90_mystic": [["DSRV", 1, ["Mystic", "Avalon"]]],
	"cw90_nr1": [["", 0, ["NR-1"]]],
	"cw90_dolphin": [["AGSS", 555, ["Dolphin"]]],
	"uscg_wmsl_legend": [["WMSL", 750, ["Bertholf", "Waesche", "Stratton", "Hamilton", "James",
			"Munro", "Kimball", "Midgett", "Stone", "Calhoun"]]],
	"usns_tao_kaiser": [["T-AO", 187, ["Henry J. Kaiser", "Joshua Humphreys", "John Lenthall", "Andrew J. Higgins"]],
			["T-AO", 193, ["Walter S. Diehl", "John Ericsson", "Leroy Grumman", "Tippecanoe", "Pecos", "Big Horn",
			"Guadalupe", "Kanawha", "Patuxent", "Yukon", "Laramie", "Rappahannock"]]],
	"usns_aoe_supply": [["T-AOE", 6, ["Supply", "Rainier", "Arctic"]], ["T-AOE", 10, ["Bridge"]]],
	"usn_cvn_nimitz": [["CVN", 68, ["Nimitz", "Dwight D. Eisenhower", "Carl Vinson", "Theodore Roosevelt",
			"Abraham Lincoln", "George Washington", "John C. Stennis", "Harry S. Truman", "Ronald Reagan", "George H.W. Bush"]]],
	"cw90_nimitz": [["CVN", 68, ["Nimitz", "Dwight D. Eisenhower", "Carl Vinson", "Theodore Roosevelt", "Abraham Lincoln"]]],
	"usn_cvn_ford": [["CVN", 78, ["Gerald R. Ford"]]],
	"usn_ddg_arleigh_burke_iia": [["DDG", 79, ["Oscar Austin", "Roosevelt", "Winston S. Churchill", "Lassen", "Howard",
			"Bulkeley", "McCampbell", "Shoup", "Mason", "Preble", "Mustin", "Chafee", "Pinckney", "Momsen", "Chung-Hoon",
			"Nitze", "James E. Williams", "Bainbridge", "Halsey", "Forrest Sherman", "Farragut", "Kidd", "Gridley",
			"Sampson", "Truxtun", "Sterett", "Dewey", "Stockdale", "Gravely", "Wayne E. Meyer", "Jason Dunham",
			"William P. Lawrence", "Spruance", "Michael Murphy", "John Finn", "Ralph Johnson", "Rafael Peralta",
			"Thomas Hudner", "Paul Ignatius", "Daniel Inouye", "Delbert D. Black", "Carl M. Levin", "Frank E. Petersen Jr.",
			"John Basilone", "Lenah Sutcliffe Higbee"]]],
	"usn_ddg_burke_iii": [["DDG", 125, ["Jack H. Lucas"]]],
	"usn_ddg_zumwalt": [["DDG", 1000, ["Zumwalt", "Michael Monsoor", "Lyndon B. Johnson"]]],
	"cw90_ticonderoga": [["CG", 52, ["Bunker Hill", "Mobile Bay", "Antietam", "Leyte Gulf",
			"San Jacinto", "Lake Champlain", "Philippine Sea", "Princeton", "Normandy", "Monterey", "Chancellorsville"]]],
	"usn_cg_ticonderoga": [["CG", 63, ["Cowpens", "Gettysburg", "Chosin", "Hue City", "Shiloh", "Anzio",
			"Vicksburg", "Lake Erie", "Cape St. George", "Vella Gulf", "Port Royal"]]],
	"cw90_spruance": [["DD", 963, ["Spruance", "Paul F. Foster", "Kinkaid", "Hewitt", "Elliot", "Arthur W. Radford",
			"Peterson", "Caron", "David R. Ray", "Oldendorf", "John Young", "Comte de Grasse", "O'Brien",
			"Merrill", "Briscoe", "Stump", "Conolly", "Moosbrugger", "John Hancock", "Nicholson", "John Rodgers",
			"Leftwich", "Cushing", "Harry W. Hill", "O'Bannon", "Thorn", "Deyo", "Ingersoll", "Fife", "Fletcher"]]],
	"cw90_perry": [["FFG", 7, ["Oliver Hazard Perry", "McInerney", "Wadsworth", "Duncan", "Clark", "George Philip",
			"Samuel Eliot Morison", "Sides", "Estocin", "Clifton Sprague"]], ["FFG", 19, ["John A. Moore",
			"Antrim", "Flatley", "Fahrion", "Lewis B. Puller", "Jack Williams", "Copeland", "Gallery", "Mahlon S. Tisdale",
			"Boone", "Stephen W. Groves", "Reid", "Stark", "John L. Hall", "Jarrett", "Aubrey Fitch"]]],
	"usn_lhd_wasp": [["LHD", 1, ["Wasp", "Essex", "Kearsarge", "Boxer", "Bataan", "Bonhomme Richard", "Iwo Jima", "Makin Island"]]],
	"usn_lha_america": [["LHA", 6, ["America", "Tripoli"]]],
	"usn_lpd_san_antonio": [["LPD", 17, ["San Antonio", "New Orleans", "Mesa Verde", "Green Bay", "New York", "San Diego",
			"Anchorage", "Arlington", "Somerset", "John P. Murtha", "Portland", "Fort Lauderdale", "Richard M. McCool Jr."]]],
	"usn_lsd_whidbey_island": [["LSD", 41, ["Whidbey Island", "Germantown", "Fort McHenry", "Gunston Hall",
			"Comstock", "Tortuga", "Rushmore", "Ashland"]]],
	"usn_lsd_harpers_ferry": [["LSD", 49, ["Harpers Ferry", "Carter Hall", "Oak Hill", "Pearl Harbor"]]],
	"usn_lcs_freedom": [["LCS", 1, ["Freedom", "Fort Worth", "Milwaukee", "Detroit", "Little Rock", "Sioux City",
			"Wichita", "Billings", "Indianapolis", "St. Louis", "Minneapolis-Saint Paul", "Cooperstown", "Marinette",
			"Nantucket", "Beloit"], 2]],
	"usn_lcs_independence": [["LCS", 2, ["Independence", "Coronado", "Jackson", "Montgomery", "Gabrielle Giffords",
			"Omaha", "Manchester", "Tulsa", "Charleston", "Cincinnati", "Kansas City", "Oakland", "Mobile", "Savannah",
			"Canberra", "Santa Barbara", "Augusta", "Kingsville"], 2]],
	"usn_lcc_blue_ridge": [["LCC", 19, ["Blue Ridge", "Mount Whitney"]]],
	"usn_esb_puller": [["ESB", 3, ["Lewis B. Puller", "Hershel “Woody” Williams", "Miguel Keith", "John L. Canley"]]],
	"usns_ah_mercy": [["T-AH", 19, ["Mercy", "Comfort"]]],
	"usns_epf_spearhead": [["T-EPF", 1, ["Spearhead", "Choctaw County", "Millinocket", "Fall River",
			"Trenton", "Brunswick", "Carson City", "Yuma", "City of Bismarck", "Burlington", "Puerto Rico", "Newport"]]],
	"usns_take_lewis_clark": [["T-AKE", 1, ["Lewis and Clark", "Sacagawea", "Alan Shepard", "Richard E. Byrd", "Robert E. Peary",
			"Amelia Earhart", "Carl Brashear", "Wally Schirra", "Matthew Perry", "Charles Drew", "Washington Chambers",
			"William McLean", "Medgar Evers", "Cesar Chavez"]]],
	"usns_tao_john_lewis": [["T-AO", 205, ["John Lewis", "Harvey Milk", "Earl Warren", "Robert F. Kennedy"]]],
	"usn_sub_ohio": [["", 0, ["Ohio", "Michigan", "Florida", "Georgia", "Henry M. Jackson", "Alabama", "Alaska",
			"Nevada", "Tennessee", "Pennsylvania", "West Virginia", "Kentucky", "Maryland", "Nebraska", "Rhode Island",
			"Maine", "Wyoming", "Louisiana"]]],
	"usn_sub_seawolf": [["SSN", 21, ["Seawolf", "Connecticut", "Jimmy Carter"]]],
	"usn_ssn_virginia": [["SSN", 774, ["Virginia", "Texas", "Hawaii", "North Carolina", "New Hampshire", "New Mexico",
			"Missouri", "California", "Mississippi", "Minnesota", "North Dakota", "John Warner", "Illinois", "Washington",
			"Colorado", "Indiana", "South Dakota", "Delaware", "Vermont", "Oregon", "Montana", "Hyman G. Rickover",
			"New Jersey", "Iowa"]]],
	"usn_sub_los_angeles": [["SSN", 751, ["San Juan", "Pasadena", "Albany", "Topeka", "Miami", "Scranton", "Alexandria",
			"Asheville", "Jefferson City", "Annapolis", "Springfield", "Columbus", "Santa Fe", "Boise", "Montpelier",
			"Charlotte", "Hampton", "Hartford", "Toledo", "Tucson", "Columbia", "Greeneville", "Cheyenne"]]],
	"cw90_los_angeles": [["SSN", 688, ["Los Angeles", "Baton Rouge", "Philadelphia", "Memphis", "Omaha", "Cincinnati",
			"Groton", "Birmingham", "New York City", "Indianapolis", "Bremerton", "Jacksonville", "Dallas", "La Jolla",
			"Phoenix", "Boston", "Baltimore", "City of Corpus Christi", "Albuquerque", "Portsmouth", "Minneapolis-Saint Paul",
			"Hyman G. Rickover", "Augusta", "San Francisco", "Atlanta", "Houston", "Norfolk", "Buffalo", "Salt Lake City",
			"Olympia", "Honolulu", "Providence", "Pittsburgh", "Chicago", "Key West", "Oklahoma City", "Louisville",
			"Helena"]], ["SSN", 750, ["Newport News"]]],
	"cw90_sturgeon": [["SSN", 637, ["Sturgeon", "Whale", "Tautog"]], ["SSN", 646, ["Grayling", "Pogy", "Aspro",
			"Sunfish", "Pargo", "Queenfish"]], ["SSN", 660, ["Sand Lance", "Lapon", "Gurnard", "Hammerhead",
			"Sea Devil", "Guitarro", "Hawkbill", "Bergall", "Spadefish"]]],
}


static func choices(id: String) -> PackedStringArray:
	var result := PackedStringArray()
	var prefix := "USS "
	if id.begins_with("usns_"):
		prefix = "USNS "
	elif id.begins_with("uscg_") or id == "cw90_polar":
		prefix = "USCGC "
	elif id == "us_agor_atlantis":
		prefix = "R/V "
	elif id == "us_hov_alvin":
		prefix = "HOV "
	elif id in ["cw90_nr1", "cw90_mystic"]:
		prefix = ""
	for block: Array in POOL.get(id, []):
		var step := int(block[3]) if block.size() == 4 else 1
		for i in block[2].size():
			var text: String = prefix + block[2][i]
			if block[0] != "":
				text += " (%s %d)" % [block[0], int(block[1])+i*step]
			result.append(text)
	return result


# A separate random stream keeps the generated fleet and its stations
# identical when the naming option changes.
var _rng := RandomNumberGenerator.new()
var _remaining := {}
var _numbered := {}


func _init(seed_value: int) -> void:
	_rng.seed = seed_value


func next_name(spec: PlatformSpec) -> String:
	var id := spec.id
	if not _remaining.has(id):
		var names := choices(id)
		for i in range(names.size()-1, 0, -1):
			var j := _rng.randi_range(0, i)
			var tmp := names[i]
			names[i] = names[j]
			names[j] = tmp
		_remaining[id] = Array(names)
	if not _remaining[id].is_empty():
		return _remaining[id].pop_back()
	_numbered[id] = int(_numbered.get(id, 0))+1
	return "%s %02d" % [spec.short_name, _numbered[id]]
