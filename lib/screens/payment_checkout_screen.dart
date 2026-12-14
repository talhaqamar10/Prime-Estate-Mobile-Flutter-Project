import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';

class PaymentCheckoutScreen extends StatefulWidget {
  final UserAccount user;
  final PackagePlan plan;

  const PaymentCheckoutScreen({
    super.key,
    required this.user,
    required this.plan,
  });

  @override
  State<PaymentCheckoutScreen> createState() => _PaymentCheckoutScreenState();
}

class _PaymentCheckoutScreenState extends State<PaymentCheckoutScreen> {
  String _selectedMethod = 'EasyPaisa';
  final _holderCtrl = TextEditingController();
  final _numberCtrl = TextEditingController();
  final _expiryCtrl = TextEditingController();
  final _cvvCtrl = TextEditingController();
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _holderCtrl.text = widget.user.fullName;
  }

  @override
  void dispose() {
    _holderCtrl.dispose();
    _numberCtrl.dispose();
    _expiryCtrl.dispose();
    _cvvCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPayment() async {
    final holder = _holderCtrl.text.trim();
    final numRaw = _numberCtrl.text.trim();

    if (holder.isEmpty) {
      _showErr('Enter Account / Card Holder Name.');
      return;
    }

    if (_selectedMethod == 'Card') {
      if (numRaw.length != 16) {
        _showErr('Enter a valid 16-digit Debit/Credit Card number.');
        return;
      }
      if (_expiryCtrl.text.trim().length < 4 || _cvvCtrl.text.trim().length != 3) {
        _showErr('Enter valid Card Expiry (MM/YY) and 3-digit CVV.');
        return;
      }
    } else {
      if (numRaw.length != 11 || !numRaw.startsWith('03')) {
        _showErr('Enter a valid 11-digit $_selectedMethod mobile number (03XXXXXXXXX).');
        return;
      }
    }

    setState(() => _isProcessing = true);

    await DatabaseService.processSecurePackagePayment(
      user: widget.user,
      plan: widget.plan,
      paymentMethod: _selectedMethod,
      accountOrCardNumber: numRaw,
      accountHolderName: holder,
    );

    if (!mounted) return;
    setState(() => _isProcessing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF065F46),
        content: Text(
          'PKR ${widget.plan.pricePkr} recorded! ${widget.plan.name} (+${widget.plan.postLimit} posts) activated.',
        ),
      ),
    );
    Navigator.pop(context, true);
  }

  void _showErr(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: const Color(0xFFB91C1C), content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCard = _selectedMethod == 'Card';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Secure Package Checkout',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ),
      body: SingleChildScrollView(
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
                  Text(
                    widget.plan.name.toUpperCase(),
                    style: const TextStyle(
                      color: Color(0xFFD4AF37),
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'PKR ${widget.plan.pricePkr}  •  ${widget.plan.postLimit} Priority Posts',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 17.5,
                    ),
                  ),
                  const Divider(color: Colors.white24, height: 20),
                  const Text(
                    'Receiving Merchant Account:',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                  Text(
                    isCard ? DatabaseService.merchantBankIban : DatabaseService.merchantEasyPaisa,
                    style: const TextStyle(
                      color: Color(0xFFD4AF37),
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Select Payment Method',
              style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F2254)),
            ),
            const SizedBox(height: 8),
            Row(
              children: ['EasyPaisa', 'JazzCash', 'Card'].map((m) {
                final selected = _selectedMethod == m;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      selected: selected,
                      selectedColor: const Color(0xFFD4AF37),
                      label: SizedBox(
                        width: double.infinity,
                        child: Text(
                          m,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: selected ? const Color(0xFF0F2254) : Colors.black87,
                          ),
                        ),
                      ),
                      onSelected: (_) {
                        setState(() {
                          _selectedMethod = m;
                          _numberCtrl.clear();
                        });
                      },
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _holderCtrl,
              decoration: InputDecoration(
                labelText: isCard ? 'Card Holder Name *' : '$_selectedMethod Account Title *',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _numberCtrl,
              keyboardType: TextInputType.number,
              maxLength: isCard ? 16 : 11,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: isCard
                    ? '16-Digit Debit / Credit Card Number *'
                    : '$_selectedMethod 11-Digit Mobile Number *',
                hintText: isCard ? '4242XXXXXXXXXXXX' : '03001234567',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            if (isCard) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _expiryCtrl,
                      keyboardType: TextInputType.datetime,
                      maxLength: 5,
                      decoration: InputDecoration(
                        labelText: 'Expiry (MM/YY) *',
                        hintText: '08/29',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _cvvCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 3,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'CVV *',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF065F46).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_user, size: 18, color: Color(0xFF065F46)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Protected Storage: Full card/CVV numbers are never written to Firestore; only masked last 4 digits are recorded.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF065F46), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F2254),
                  foregroundColor: const Color(0xFFD4AF37),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _isProcessing ? null : _submitPayment,
                icon: _isProcessing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Color(0xFFD4AF37), strokeWidth: 2),
                      )
                    : const Icon(Icons.lock),
                label: Text(
                  'PAY PKR ${widget.plan.pricePkr} & ACTIVATE',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}