# Regional Catalog System

## Purpose

The catalog keeps each product's existing `ProductData.region` as its detailed culinary origin (for example, `Betawi`, `Banyumas`, or `Kalimantan Selatan`). The Regional Catalog System derives a broad island-group filter from that value. This avoids changing product IDs, saved progression, or existing product resources.

## Broad groups

| Group ID | UI label | Current metadata values mapped to the group |
|---|---|---|
| `sumatra` | Sumatra | Aceh, Sumatra, Sumatra Barat, Sumatra Selatan, and other Sumatra provinces |
| `jawa` | Jawa | Jawa, Jawa/Madura, Jawa Barat, Jawa Timur, Yogyakarta, Banyumas, Betawi, Sunda, and other Java subregions |
| `kalimantan` | Kalimantan | Kalimantan and its provinces |
| `sulawesi` | Sulawesi | Sulawesi and its provinces, including Gorontalo |
| `bali_nusa_tenggara` | Bali & Nusa Tenggara | Bali, Lombok, NTB, NTT, and Nusa Tenggara province labels |
| `maluku_papua` | Maluku & Papua | Maluku/Papua and Maluku/Papua province labels |
| `national` | Nasional | Products intentionally classified as nationally popular |
| `other` | Wilayah Lainnya | Unmapped or newly introduced region values |

The canonical mapping currently lives in `scripts/data/product_catalog.gd` (`REGION_TO_GROUP`). When a new detailed region is added to product metadata, map it to a broad group there. Unknown values remain discoverable under `Wilayah Lainnya` rather than disappearing from the catalog.

## Search and filtering

- Existing category filters remain unchanged.
- The region dropdown filters by broad group.
- Search matches product display name, product ID, detailed region, and broad group label.
- Search, category, and region filters can be combined.
- The `all` group clears the regional filter.

## Compatibility

This feature does not modify product IDs, `ProductData.region`, unlock requirements, cooking station IDs, economy values, or save schema. The regional group is derived at query time and is not persisted in save data.
