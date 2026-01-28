/// Merchant Configuration System
/// Supports multiple branches with different policies and branding

class MerchantConfig {
  final String id;
  final String name;
  final String shortName;
  final String tagline;
  final String address;
  final String province;
  final String facebookPage;
  final String cellNumbers;
  final String tin;
  final String logoAsset;
  final String baseUrl;
  final String paymentUrl;

  // Reading Policy
  final int seniorDiscountConsumptionLimit;
  final List<String> penaltyExemptAccounts;
  final Map<String, double> franchiseDiscounts;
  final bool hasFranchiseTax; // Morong has franchise tax added to bills

  // Billing Policy
  final int dueDays; // Days after billing for due date
  final int disconnectionDays; // Days after due date for disconnection
  final int penaltyDays; // Days after due date for penalty
  final double fallbackPenaltyRate; // Fallback penalty rate if no config found

  const MerchantConfig({
    required this.id,
    required this.name,
    required this.shortName,
    required this.tagline,
    required this.address,
    required this.province,
    required this.facebookPage,
    required this.cellNumbers,
    required this.tin,
    required this.logoAsset,
    required this.baseUrl,
    required this.paymentUrl,
    required this.seniorDiscountConsumptionLimit,
    required this.penaltyExemptAccounts,
    required this.franchiseDiscounts,
    this.hasFranchiseTax = false,
    this.dueDays = 15,
    this.disconnectionDays = 7,
    this.penaltyDays = 1,
    this.fallbackPenaltyRate = 0.15,
  });
}

/// ============================================================================
/// STA. RITA WATER DISTRICT CONFIGURATION
/// ============================================================================
const staritaConfig = MerchantConfig(
  id: 'starita',
  name: 'Sta. Rita Water District',
  shortName: 'SRWD',
  tagline: 'Republic of the Philippines',
  address: 'Zone 6 Dila-Dila, Santa Rita, Pampanga',
  province: 'Pampanga',
  facebookPage: 'Sta. Rita Water District',
  cellNumbers: '0917-103-2421 | 0917-104-7196',
  tin: '261-304-832-000 Non VAT',
  logoAsset: 'assets/images/client-sta.png',
  baseUrl: 'http://38.226.41.4:8084/api',
  paymentUrl: 'https://novupay.ph/api/novustream/starita/payment-request',
  seniorDiscountConsumptionLimit: 10,
  dueDays: 15,
  disconnectionDays: 7,
  penaltyDays: 1,
  fallbackPenaltyRate: 0.20,
  hasFranchiseTax: false,

  // Franchise discount accounts for Sta. Rita
  franchiseDiscounts: {
    '011-22-011450': 0.02, // 2%
    '091-22-092230': 0.05, // 5%
    '111-22-111720': 0.02, // 2%
  },

  // Penalty exempt accounts for Sta. Rita
  penaltyExemptAccounts: [
    '011-22-011450', // San Basilio High School
    '031-22-030360', // San Basilio Brgy Hall
    '031-22-030220', // San Basilio Health Center
    '011-22-011350', // San Basilio Covered Court
    '081-22-082580', // Dila-Dila Gym
    '081-22-082560', // Dila-Dila Sports Center
    '081-22-082570', // Dila-Dila Daycare
    '101-22-102580', // Dila-Dila Senior Citizen
    '081-22-080980', // Dila-Dila Brgy Hall
    '111-22-111720', // Holy Family Elementary School
    '091-22-092230', // Material Recovery Facilities
    '061-22-060250', // VDLR Parish
    '071-22-073120', // MUN. OF STA. RITA, DIALYSIS CENTER
    '111-22-110290', // Aetahanan
    '111-22-111650', // HOLY FAMILY DAY CARE CENTER
  ],
);

/// ============================================================================
/// MORONG BATAAN WATER DISTRICT CONFIGURATION
/// ============================================================================
const morongConfig = MerchantConfig(
  id: 'morong',
  name: 'Morong Water District',
  shortName: 'MWD',
  tagline: 'Republic of the Philippines',
  address: 'Zamora Extension, Poblacion Morong Bataan',
  province: 'Bataan',
  facebookPage: 'Morong Water District',
  cellNumbers: '0908-396-1654',
  tin: '275-087-677-000',
  logoAsset: 'assets/images/client-morong.png',
  baseUrl: 'http://38.226.41.4:8085/api',
  paymentUrl: 'https://novupay.ph/api/novustream/morong/payment-request',
  seniorDiscountConsumptionLimit: 10, // From global_ruling.snr_dc_rule
  dueDays: 13, // Morong uses 13-14 days depending on zone
  disconnectionDays: 15, // 15 days after due date
  penaltyDays: 1,
  fallbackPenaltyRate: 0.15, // 15% fallback penalty
  hasFranchiseTax: true, // Morong adds franchise tax to bills

  // Franchise discount accounts for Morong (hardcoded in controller)
  franchiseDiscounts: {
    '011-22-011450': 0.02, // 2%
    '091-22-092230': 0.05, // 5%
    '111-22-111720': 0.02, // 2%
  },

  // Penalty exempt accounts for Morong (government/institutional)
  penaltyExemptAccounts: [
    '011-12-00036', // MORONG ELEMENTARY SCHOOL
    '011-12-00072', // DSWD
    '021-12-00270', // SENIOR CITIZEN PARK
    '031-12-00459', // BINARITAN ELEMENTARY SCHOOL
    '051-12-00056', // MORONG FIRE STATION
    '051-12-00107', // POLICE OUTPOST
    '051-32-00033', // MORONG SLAUGHTER HOUSE (COMM)
    '051-32-00035', // MORONG TERMINAL
    '051-32-00203', // MUNICIPALITY OF MORONG
    '051-32-00311', // TOURISM HERITAGE CENTER
    '061-12-00006', // MORONG MUNICIPAL HALL/1
    '061-12-00007', // MORONG MUNICIPAL HALL/2
    '061-12-00008', // RURAL HEALTH CENTER
    '071-12-00134', // DAY CARE CENTER/1
    '071-12-00191', // MORONG NATIONAL HIGH SCHOOL
    '071-12-00192', // MORONG SENIOR HIGH SCHOOL
    '071-24-00193', // MORONG NATIONAL HIGH SCHOOL 2 JUNIOR HIGH
    '071-22-00253', // EVACUATION CENTER
    '081-12-00203', // PANIBATUHAN ELEMENTARY SCHOOL
    '101-22-00046', // NAGBALAYONG ELEMENTARY SCHOOL
    '111-12-00181', // FACUNDO ANGELES MEM. ELEM. SCH
    '114-12-00803', // MNHS - SENIOR HIGH 2
    '121-12-00154', // MABAYO ELEMENTARY SCHOOL
    '121-12-00830', // MNHS-MABAYO ANNEX
    '131-22-00081', // MINANGA ELEM. SCHOOL
  ],
);

/// ============================================================================
/// MERCHANT REGISTRY
/// ============================================================================
class MerchantRegistry {
  static const Map<String, MerchantConfig> _merchants = {
    'starita': staritaConfig,
    'morong': morongConfig,
  };

  static MerchantConfig get(String merchantId) {
    return _merchants[merchantId] ?? staritaConfig;
  }

  static List<MerchantConfig> getAll() {
    return _merchants.values.toList();
  }

  static bool exists(String merchantId) {
    return _merchants.containsKey(merchantId);
  }
}

/// Global merchant context - set after login
class MerchantContext {
  static MerchantConfig? _current;

  static void set(String merchantId) {
    _current = MerchantRegistry.get(merchantId);
  }

  static MerchantConfig get current {
    return _current ?? staritaConfig;
  }

  static bool get isSet => _current != null;
}
