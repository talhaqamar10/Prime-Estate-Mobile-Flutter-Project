import 'package:flutter/material.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';

class ConstructionCalculatorScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const ConstructionCalculatorScreen({super.key, this.onBack});

  @override
  State<ConstructionCalculatorScreen> createState() => _ConstructionCalculatorScreenState();
}

class _ConstructionCalculatorScreenState extends State<ConstructionCalculatorScreen> {
  List<MaterialRate> _rates = [];
  UserAccount? _currentUser;
  bool _loading = true;

  double _plotMarla = 5.0;
  int _floors = 2; // 1 = Single, 2 = Double, 3 = Triple
  bool _isFurnished = true;

  @override
  void initState() {
    super.initState();
    _loadRates();
  }

  Future<void> _loadRates() async {
    setState(() => _loading = true);
    final user = await DatabaseService.getCurrentUser();
    final rates = await DatabaseService.fetchMaterialRates();
    if (mounted) {
      setState(() {
        _currentUser = user;
        _rates = rates;
        _loading = false;
      });
    }
  }

  double get _coveredAreaSqFt {
    // Standard Pakistani residential covered area factor (~272.25 sq.ft per Marla * 0.78 coverage per floor)
    return _plotMarla * 272.25 * 0.78 * _floors;
  }

  String _formatPkr(double amount) {
    if (amount >= 10000000) {
      return 'PKR ${(amount / 10000000).toStringAsFixed(2)} Crore';
    } else if (amount >= 100000) {
      return 'PKR ${(amount / 100000).toStringAsFixed(2)} Lac';
    }
    return 'PKR ${amount.round()}';
  }

  void _openEditRateDialog(MaterialRate rate) {
    final priceCtrl = TextEditingController(text: rate.unitPricePkr.toStringAsFixed(0));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Rate: ${rate.materialName}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: priceCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'Unit Price in PKR per ${rate.unitLabel}'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F2254),
              foregroundColor: const Color(0xFFD4AF37),
            ),
            onPressed: () async {
              final val = double.tryParse(priceCtrl.text.trim()) ?? rate.unitPricePkr;
              await DatabaseService.updateMaterialRate(rate.rateKey, val);
              if (ctx.mounted) Navigator.pop(ctx);
              _loadRates();
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _openAddMaterialDialog() {
    final nameCtrl = TextEditingController();
    final unitCtrl = TextEditingController(text: 'Sq.Ft');
    final priceCtrl = TextEditingController();
    final greyCtrl = TextEditingController(text: '0.0');
    final furnCtrl = TextEditingController(text: '1.0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add New Construction Material', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Material Name (e.g. Marble Slabs)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: unitCtrl,
                      decoration: const InputDecoration(labelText: 'Unit (e.g. Sq.Ft, Bags)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: priceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Unit Price (PKR)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: greyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Grey Qty / Sq.Ft'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: furnCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Furnished Qty / Sq.Ft'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F2254),
              foregroundColor: const Color(0xFFD4AF37),
            ),
            onPressed: () async {
              final mName = nameCtrl.text.trim();
              final price = double.tryParse(priceCtrl.text.trim()) ?? 0;
              if (mName.isEmpty || price <= 0) return;

              final key = 'mat_${DateTime.now().millisecondsSinceEpoch}';
              final newRate = MaterialRate(
                rateKey: key,
                materialName: mName,
                unitLabel: unitCtrl.text.trim().isEmpty ? 'Unit' : unitCtrl.text.trim(),
                unitPricePkr: price,
                greyQtyPerSqFt: double.tryParse(greyCtrl.text.trim()) ?? 0.0,
                furnishedQtyPerSqFt: double.tryParse(furnCtrl.text.trim()) ?? 1.0,
              );
              await DatabaseService.saveOrAddMaterialRate(newRate);
              if (ctx.mounted) Navigator.pop(ctx);
              _loadRates();
            },
            child: const Text('Add Material'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _currentUser?.isAdmin == true;
    final area = _coveredAreaSqFt;

    double totalCost = 0;
    for (final r in _rates) {
      final qtyPerSq = _isFurnished ? r.furnishedQtyPerSqFt : r.greyQtyPerSqFt;
      totalCost += area * qtyPerSq * r.unitPricePkr;
    }

    return Scaffold(
      appBar: AppBar(
        leading: widget.onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                onPressed: widget.onBack,
              )
            : null,
        title: const Text(
          'Construction Cost Estimator',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (isAdmin)
            TextButton.icon(
              onPressed: _openAddMaterialDialog,
              icon: const Icon(Icons.add_circle_outline, color: Color(0xFFD4AF37), size: 18),
              label: const Text(
                'Add Material',
                style: TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.w800, fontSize: 12),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F2254),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ESTIMATED TOTAL CONSTRUCTION BUDGET',
                          style: TextStyle(
                            color: Color(0xFFD4AF37),
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatPkr(totalCost),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Covered Area: ${area.round()} Sq.Ft • ${_isFurnished ? "Turnkey Furnished" : "Grey Structure"}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Plot Size: ${_plotMarla.toInt()} Marla',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F2254)),
                          ),
                          Slider(
                            value: _plotMarla,
                            min: 3,
                            max: 20,
                            divisions: 17,
                            activeColor: const Color(0xFF0F2254),
                            label: '${_plotMarla.toInt()} Marla',
                            onChanged: (v) => setState(() => _plotMarla = v),
                          ),
                          const Text(
                            'Storeys / Floors',
                            style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F2254)),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [1, 2, 3].map((f) {
                              final selected = _floors == f;
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: ChoiceChip(
                                    selected: selected,
                                    selectedColor: const Color(0xFFD4AF37),
                                    label: SizedBox(
                                      width: double.infinity,
                                      child: Text(
                                        '$f Floor${f > 1 ? "s" : ""}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                      ),
                                    ),
                                    onSelected: (_) => setState(() => _floors = f),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Complete Furnished Finishing',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            subtitle: const Text('Turn OFF for Grey Structure only'),
                            value: _isFurnished,
                            onChanged: (v) => setState(() => _isFurnished = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Material & Labor Breakdown',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF0F2254)),
                        ),
                      ),
                      if (isAdmin)
                        const Text(
                          'Tap any rate to edit',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF065F46), fontWeight: FontWeight.w700),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._rates.map((r) {
                    final qty = area * (_isFurnished ? r.furnishedQtyPerSqFt : r.greyQtyPerSqFt);
                    final cost = qty * r.unitPricePkr;
                    if (qty <= 0 && !isAdmin) return const SizedBox.shrink();

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          r.materialName,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        subtitle: Text(
                          'Qty: ${qty.toStringAsFixed(1)} ${r.unitLabel}  •  Rate: PKR ${r.unitPricePkr.toStringAsFixed(0)}/${r.unitLabel}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatPkr(cost),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12.5,
                                color: Color(0xFF065F46),
                              ),
                            ),
                            if (isAdmin)
                              IconButton(
                                icon: const Icon(Icons.edit, size: 18, color: Color(0xFF0F2254)),
                                onPressed: () => _openEditRateDialog(r),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}