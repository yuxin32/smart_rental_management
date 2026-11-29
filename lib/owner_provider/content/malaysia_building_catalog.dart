/// Public name/locality suggestions, checked against developer publications.
/// These are not rental units, ownership claims, vacancy or available services.
/// Exact addresses, blocks, room counts and pins must be supplied by the Owner.
class MalaysiaBuilding {
  const MalaysiaBuilding(
    this.name,
    this.locality,
    this.state,
    this.areaId,
    this.sourceUrl,
  );
  final String name, locality, state, areaId, sourceUrl;

  Map<String, dynamic> get suggestion => {
    'building_name': name,
    'locality': locality,
    'state': state,
    'area_id': areaId,
    'catalog': true,
  };
}

/// Initial curated list, not a comprehensive Malaysian property registry.
const malaysiaBuildingCatalog = <MalaysiaBuilding>[
  MalaysiaBuilding(
    'Platinum Lake PV10',
    'Setapak',
    'Kuala Lumpur',
    'my-kl-setapak',
    'https://www.platinumvictory.com/our-development/completed-project/',
  ),
  MalaysiaBuilding(
    'Platinum Lake PV12',
    'Setapak',
    'Kuala Lumpur',
    'my-kl-setapak',
    'https://www.platinumvictory.com/company-overview/',
  ),
  MalaysiaBuilding(
    'PV15 Residences',
    'Setapak',
    'Kuala Lumpur',
    'my-kl-setapak',
    'https://www.platinumvictory.com/our-development/completed-project/',
  ),
  MalaysiaBuilding(
    'PV16 Residences',
    'Setapak',
    'Kuala Lumpur',
    'my-kl-setapak',
    'https://www.platinumvictory.com/our-development/completed-project/',
  ),
  MalaysiaBuilding(
    'PV18 Residences',
    'Setapak',
    'Kuala Lumpur',
    'my-kl-setapak',
    'https://www.platinumvictory.com/our-development/completed-project/',
  ),
  MalaysiaBuilding(
    'M Adora',
    'Wangsa Maju',
    'Kuala Lumpur',
    'my-kl-wangsa-maju',
    'https://www.mahsing.com.my/projects/m-adora/',
  ),
  MalaysiaBuilding(
    'M Centura',
    'Sentul',
    'Kuala Lumpur',
    'my-kl-sentul',
    'https://www.mahsing.com.my/projects/m-centura/',
  ),
  MalaysiaBuilding(
    'M Vertica',
    'Cheras',
    'Kuala Lumpur',
    'my-kl-cheras',
    'https://www.mahsing.com.my/projects/m-vertica-cheras/',
  ),
  MalaysiaBuilding(
    'Lakeville Residence',
    'Taman Wahyu',
    'Kuala Lumpur',
    'my-kl',
    'https://www.mahsing.com.my/projects/lakeville-residence-kl/',
  ),
  MalaysiaBuilding(
    'South Brooks',
    'Desa ParkCity',
    'Kuala Lumpur',
    'my-kl',
    'https://desaparkcity.com/southbrooks/',
  ),
  MalaysiaBuilding(
    'Cantara Residences',
    'Ara Damansara, Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://www.simedarbyproperty.com/ara-damansara/cantara-residences',
  ),
  MalaysiaBuilding(
    'Arnica, Tropicana Gardens',
    'Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://tropicanacorp.com.my/collection-detail/5/bayberry-serviced-residences',
  ),
  MalaysiaBuilding(
    'Bayberry, Tropicana Gardens',
    'Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://tropicanacorp.com.my/collection-detail/5/bayberry-serviced-residences',
  ),
  MalaysiaBuilding(
    'Cyperus, Tropicana Gardens',
    'Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://tropicanacorp.com.my/collection-detail/5/bayberry-serviced-residences',
  ),
  MalaysiaBuilding(
    'Dianthus, Tropicana Gardens',
    'Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://tropicanacorp.com.my/collection-detail/5/bayberry-serviced-residences',
  ),
  MalaysiaBuilding(
    'Pandora, Tropicana Metropark',
    'Subang Jaya',
    'Selangor',
    'my-sgr-subang',
    'https://tropicanacorp.com.my/contact-us/main-contact/t100xtended',
  ),
  MalaysiaBuilding(
    'Paloma, Tropicana Metropark',
    'Subang Jaya',
    'Selangor',
    'my-sgr-subang',
    'https://tropicanacorp.com.my/contact-us/main-contact/t100xtended',
  ),
  MalaysiaBuilding(
    'Paisley, Tropicana Metropark',
    'Subang Jaya',
    'Selangor',
    'my-sgr-subang',
    'https://www.tropicanacorp.com.my/collection-detail-2/39',
  ),
  MalaysiaBuilding(
    'SouthPlace Residences, Tropicana Metropark',
    'Subang Jaya',
    'Selangor',
    'my-sgr-subang',
    'https://www.insage.com.my/interactiveAR/TROP/interactiveAR2024/378/',
  ),
  MalaysiaBuilding(
    'Casa Damansara 1',
    'Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://www.insage.com.my/Upload/Docs/TROP/TROP%20-%20AR2025.pdf',
  ),
  MalaysiaBuilding(
    'Casa Damansara 2',
    'Petaling Jaya',
    'Selangor',
    'my-sgr-pj',
    'https://www.insage.com.my/Upload/Docs/TROP/TROP%20-%20AR2025.pdf',
  ),
];
