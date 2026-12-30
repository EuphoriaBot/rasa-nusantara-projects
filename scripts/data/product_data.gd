class_name ProductData
extends Resource

# Configuration
const MAX_CURRENCY_AMOUNT: int = 9007199254740991
const DEFAULT_INGREDIENT_COST_RATIO: float = 0.4

# Product identity
@export_group("Identity")
@export var product_id: String = ""
@export var display_name: String = ""
@export_enum("drink", "food") var category: String = "drink"
@export_multiline var description: String = ""

# More specific catalog grouping for Indonesian dishes.
@export_group("Catalog Metadata")
@export_enum("main_course", "soup", "snack", "drink") var dish_type: String = "drink"
@export var region: String = "Nasional"

# Product economy
@export_group("Economy")
@export var sale_price: int = 0
@export var base_cooking_duration: float = 3.0
@export_range(0.0, 0.95, 0.01) var ingredient_cost_ratio: float = DEFAULT_INGREDIENT_COST_RATIO

# Production requirements
@export_group("Production")
@export var production_station_id: String = ""

# Product progression
@export_group("Progression")
@export var starts_unlocked: bool = false
@export var unlock_cost: int = 0
@export var required_business_level: int = 1

# Visual resources
@export_group("Visual")
@export var icon: Texture2D
@export var detail_icon: Texture2D


# Public validation
func is_valid() -> bool:
    return validate().is_empty()


func validate() -> String:
    if not _is_valid_id(product_id):
        return "Invalid product ID."

    if display_name.strip_edges().is_empty():
        return "Product name cannot be empty."

    if category not in ["drink", "food"]:
        return "Invalid product category."

    if dish_type not in ["main_course", "soup", "snack", "drink"]:
        return "Invalid dish type."

    if region.strip_edges().is_empty():
        return "Product region cannot be empty."

    if category == "drink" and dish_type != "drink":
        return "Drink category must use the drink dish type."

    if category == "food" and dish_type == "drink":
        return "Food category cannot use the drink dish type."

    if sale_price <= 0 or sale_price > MAX_CURRENCY_AMOUNT:
        return "Invalid product sale price."

    if not is_finite(base_cooking_duration) or base_cooking_duration <= 0.0:
        return "Invalid cooking duration."

    if not is_finite(ingredient_cost_ratio):
        return "Invalid ingredient cost ratio."
    if ingredient_cost_ratio < 0.0 or ingredient_cost_ratio > 0.95:
        return "Ingredient cost ratio must be between 0 and 0.95."

    if not _is_valid_id(production_station_id):
        return "Invalid production station ID."

    if unlock_cost < 0 or unlock_cost > MAX_CURRENCY_AMOUNT:
        return "Invalid unlock cost."

    if required_business_level < 1:
        return "Invalid required business level."

    if starts_unlocked:
        if unlock_cost != 0:
            return "Starting products must be free."
        if required_business_level != 1:
            return "Starting products must require level 1."

    return ""


func _is_valid_id(value: String) -> bool:
    return (
        not value.is_empty()
        and value.is_valid_identifier()
        and value == value.to_lower()
    )


func get_ingredient_cost() -> int:
    if sale_price <= 0 or not is_finite(ingredient_cost_ratio):
        return 0
    return clampi(
        roundi(float(sale_price) * ingredient_cost_ratio),
        0,
        sale_price
    )
