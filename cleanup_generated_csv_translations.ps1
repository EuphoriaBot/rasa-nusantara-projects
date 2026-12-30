param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectRoot
)

$ErrorActionPreference = "Stop"
$resolvedRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
$projectFile = Join-Path $resolvedRoot "project.godot"
if (-not (Test-Path -LiteralPath $projectFile -PathType Leaf)) {
    throw "project.godot tidak ditemukan di ProjectRoot: $resolvedRoot"
}

# These are generated CSV Translation outputs listed in the original .csv.import files.
# They are not referenced by scripts, scenes, resources, or project.godot.
$generatedTranslations = @(
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.balancing.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.category.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.dish.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.display.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.duration.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.production.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.region.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.regional.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.required.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.sale.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.starts.translation",
    "assets\food\metadata\BATCH3_RUNTIME_BALANCING.unlock.translation",
    "assets\food\metadata\catalog.base.translation",
    "assets\food\metadata\catalog.batch.translation",
    "assets\food\metadata\catalog.catatan.translation",
    "assets\food\metadata\catalog.deskripsi.translation",
    "assets\food\metadata\catalog.dish.translation",
    "assets\food\metadata\catalog.kategori.translation",
    "assets\food\metadata\catalog.level.translation",
    "assets\food\metadata\catalog.nama.translation",
    "assets\food\metadata\catalog.production.translation",
    "assets\food\metadata\catalog.region.translation",
    "assets\food\metadata\catalog.sale.translation",
    "assets\food\metadata\catalog.slug.translation",
    "assets\food\metadata\catalog.starts.translation",
    "assets\food\metadata\catalog.status.translation",
    "assets\food\metadata\catalog.unlock.translation",
    "assets\food\metadata\catalog.wadah.translation",
    "assets\food\metadata\qa_report.jumlah.translation",
    "assets\food\metadata\qa_report.piksel.translation",
    "assets\food\metadata\qa_report.rasio.translation",
    "assets\food\metadata\qa_report.status.translation",
    "assets\food\metadata\qa_report.ukuran.translation",
    "data\active_economy_scenarios.average.translation",
    "data\active_economy_scenarios.completed.translation",
    "data\active_economy_scenarios.gross.translation",
    "data\active_economy_scenarios.ingredient.translation",
    "data\active_economy_scenarios.net.translation",
    "data\active_economy_scenarios.theoretical.translation",
    "data\business_progression_economy.business.translation",
    "data\business_progression_economy.cumulative.translation",
    "data\business_progression_economy.max.translation",
    "data\business_progression_economy.required.translation",
    "data\business_progression_economy.upgrade.translation",
    "data\employee_hiring_costs.default.translation",
    "data\employee_hiring_costs.display.translation",
    "data\employee_hiring_costs.hire.translation",
    "data\employee_hiring_costs.required.translation",
    "data\employee_hiring_costs.role.translation",
    "data\employee_hiring_costs.unlocks.translation",
    "data\offline_earnings_scenarios.current.translation",
    "data\offline_earnings_scenarios.estimated.translation",
    "data\offline_earnings_scenarios.illustrative.translation",
    "data\product_economy.base.translation",
    "data\product_economy.display.translation",
    "data\product_economy.gross.translation",
    "data\product_economy.production.translation",
    "data\product_economy.required.translation",
    "data\product_economy.sale.translation",
    "data\product_economy.starts.translation",
    "data\product_economy.unlock.translation",
    "data\product_ingredient_cost_assumptions.contribution.translation",
    "data\product_ingredient_cost_assumptions.display.translation",
    "data\product_ingredient_cost_assumptions.estimated.translation",
    "data\product_ingredient_cost_assumptions.ingredient.translation",
    "data\product_ingredient_cost_assumptions.sale.translation",
    "data\product_unlock_progression.cumulative.translation",
    "data\product_unlock_progression.new.translation",
    "data\production_upgrade_curve.cumulative.translation",
    "data\production_upgrade_curve.next.translation",
    "data\production_upgrade_curve.speed.translation",
    "data\station_product_economy.max.translation",
    "data\station_product_economy.mean.translation",
    "data\station_product_economy.min.translation",
    "data\station_product_economy.product.translation",
    "data\station_unlocks.display.translation",
    "data\station_unlocks.required.translation",
    "data\station_unlocks.starts.translation",
    "data\station_unlocks.unlock.translation"
)

$removed = 0
foreach ($relativePath in $generatedTranslations) {
    $target = Join-Path $resolvedRoot $relativePath
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        Remove-Item -LiteralPath $target -Force
        $removed++
    }
}
Write-Host "Selesai: $removed file .translation hasil impor CSV dihapus." -ForegroundColor Green
Write-Host "File CSV sumber tetap dipertahankan." -ForegroundColor Green
