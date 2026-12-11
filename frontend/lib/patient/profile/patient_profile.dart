import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/config/app_config.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:flutter/services.dart';

const Color _primaryColor = AppColors.brandPrimary;
const Color _cardColor = AppColors.bgSurface;

class PatientProfileScreen extends StatefulWidget {
  final VoidCallback? onProfileUpdated; // callback to refresh parent
  final bool embedded;
  const PatientProfileScreen({
    super.key,
    this.onProfileUpdated,
    this.embedded = false,
  });

  @override
  State<PatientProfileScreen> createState() => _PatientProfileScreenState();
}

class _PatientProfileScreenState extends State<PatientProfileScreen> {
  final ApiService _api = ApiService();
  Map<String, dynamic>? _profile;
  bool _loading = true;
  String? _error;
  late final Razorpay _razorpay;
  String? _currentOrderId;
  String? _activeRazorpayKeyId;

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    _loadProfile();
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) async {
    try {
      if (_currentOrderId == null) return;
      final token = await TokenStorage.getToken();
      // Verify and credit wallet
      final verifyRes = await _api.post('/payment/verify', {
        'rzO_ID': _currentOrderId ?? '',
        'rzP_ID': response.paymentId ?? '',
        'rzSign': response.signature ?? '',
        'patientId': _profile?['_id'],
        'amount': int.tryParse(_topUpAmount?.toString() ?? '0') ?? 0,
      }, token: token);
      if (verifyRes['success'] == true) {
        // refresh profile to reflect new balance
        await _loadProfile();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wallet credited successfully')));
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment verified but credit failed')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Top-up verify failed: $e')));
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment error: ${response.message}')));
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('External wallet chosen: ${response.walletName}')));
  }

  int? _topUpAmount;

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) throw Exception('Not authenticated');
      final res = await _api.get('/patient/profile', token: token);
      final p = res['fullPatientInfo'] as Map<String, dynamic>?;
      if (p == null) throw Exception('Profile not found');
      if (mounted) setState(() => _profile = p);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startTopUp() async {
    // Ask user for amount
    final amountCtrl = TextEditingController();
    var submitting = false;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return AlertDialog(
          backgroundColor: _cardColor,
          title: Text('Add Money to Wallet',
              style: GoogleFonts.poppins(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: GoogleFonts.manrope(color: AppColors.textPrimary),
                decoration: const InputDecoration(hintText: 'Amount (INR)'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final amtStr = amountCtrl.text.trim();
                      final amt = int.tryParse(amtStr);
                      if (amt == null || amt <= 0) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Enter a valid amount')));
                        }
                        return;
                      }
                      setS(() => submitting = true);
                      Navigator.pop(ctx);
                      await _createAndOpenOrder(amt);
                    },
              child: submitting
                  ? const CircularProgressIndicator()
                  : const Text('Proceed'),
            ),
          ],
        );
      }),
    );
  }

  Future<void> _createAndOpenOrder(int amount) async {
    try {
      final token = await TokenStorage.getToken();
      final orderRes = await _api.post('/payment', {'fees': amount}, token: token);
      if (orderRes['success'] != true) throw Exception('Order creation failed');
      final order = orderRes['order'] as Map<String, dynamic>?;
      final orderId = order?['id'] as String?;
      if (orderId == null) throw Exception('No order id');
      final keyId = (orderRes['key_id'] as String?)?.trim();
      final resolvedKey = (keyId != null && keyId.isNotEmpty)
          ? keyId
          : AppConfig.razorpayKeyId;
      if (resolvedKey.isEmpty) {
        throw Exception('Razorpay Key ID is not configured on server');
      }
      _currentOrderId = orderId;
      _activeRazorpayKeyId = resolvedKey;
      _topUpAmount = amount;
      final options = {
        'key': _activeRazorpayKeyId,
        'order_id': orderId,
        'name': 'BitByBit Health',
        'description': 'Wallet Top-up',
        'currency': 'INR',
        'prefill': {'contact': _profile?['phoneNo'] ?? '', 'email': _profile?['email'] ?? ''},
        'theme': {'color': '#1D1F8C'},
      };
      _razorpay.open(options);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Top-up failed: $e')));
    }
  }

  Future<void> _updateProfile(String name, String email, String phoneNo) async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) throw Exception('Not authenticated');

      final payload = {
        "name": name,
        "email": email,
        "phoneNo": phoneNo
      };

      final res = await _api.post('/patient/edit', payload, token: token);
      
      if (res['patient'] != null) {
        if (mounted) {
          setState(() {
            _profile = res['patient'] as Map<String, dynamic>;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile updated successfully'), backgroundColor: Colors.green),
          );
          if (widget.onProfileUpdated != null) {
            widget.onProfileUpdated!();
          }
        }
      } else {
        throw Exception('Failed to update profile');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showEditDialog() {
    final nameCtrl = TextEditingController(text: _profile?['name'] ?? '');
    final emailCtrl = TextEditingController(text: _profile?['email'] ?? '');
    final phoneCtrl = TextEditingController(text: _profile?['phoneNo'] ?? '');

    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _cardColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                'Edit Profile',
                style: GoogleFonts.poppins(
                    color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Phone No.'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                  child: Text('Cancel',
                      style: GoogleFonts.manrope(color: AppColors.statusDanger)),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          setDialogState(() => isSubmitting = true);
                          await _updateProfile(
                            nameCtrl.text.trim(),
                            emailCtrl.text.trim(),
                            phoneCtrl.text.trim(),
                          );
                          if (mounted && Navigator.canPop(ctx)) {
                            Navigator.pop(ctx);
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation(Colors.white)),
                        )
                      : Text('Save',
                          style: GoogleFonts.manrope(
                              color: Colors.white,
                              fontWeight: FontWeight.w600)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      appBar: widget.embedded
          ? null
          : AppBar(
              centerTitle: true,
              title: Text('My Profile',
                  style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600)),
              actions: [
                if (!_loading && _profile != null)
                  IconButton(
                    icon: const Icon(Icons.edit, color: AppColors.textPrimary),
                    onPressed: _showEditDialog,
                    tooltip: 'Edit Profile',
                  ),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _primaryColor))
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary)))
              : SingleChildScrollView(
                  child: ConsultMaxWidthContainer(
                    maxWidth: 820,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: AppColors.navBackground,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              const CircleAvatar(
                                  radius: 40,
                                  backgroundColor: AppColors.navSurface,
                                  child: Icon(Icons.person,
                                      size: 44, color: Colors.white)),
                              const SizedBox(height: 12),
                              Text(_profile?['name'] ?? 'Patient',
                                  style: GoogleFonts.poppins(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white)),
                              const SizedBox(height: 4),
                              Text(_profile?['role'] ?? 'Patient',
                                  style: GoogleFonts.manrope(
                                      fontSize: 14,
                                      color: const Color(0xFF5EEAD4))),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildInfoCard(
                          title: 'Contact Information',
                          children: [
                            ProfileTile(
                                icon: Icons.email_outlined,
                                title: 'Email',
                                value: _profile?['email'] ?? ''),
                            const SizedBox(height: 12),
                            ProfileTile(
                                icon: Icons.phone,
                                title: 'Phone',
                                value: _profile?['phoneNo'] ?? ''),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildInfoCard(
                          title: 'Account',
                          children: [
                            ProfileTile(
                                icon: Icons.calendar_today,
                                title: 'Joined',
                                value: _formatDate(_profile?['createdAt'])),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildInfoCard(
                          title: 'Wallet',
                          children: [
                            ProfileTile(
                              icon: Icons.account_balance_wallet_outlined,
                              title: 'Balance',
                              value: (_profile?['balance'] ?? 0).toString(),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _startTopUp,
                                child: const Text('Add Money to Wallet'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildInfoCard(
                          title: 'Family Access & Consent',
                          children: [
                            Text(
                              'Invite trusted family members by email to view your appointments, care timeline, and permitted reports using their own private login.',
                              style: GoogleFonts.manrope(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => Navigator.of(context)
                                    .pushNamed(AppRoutes.familyCare),
                                icon: const Icon(Icons.group_add_outlined,
                                    size: 18),
                                label: const Text(
                                    'Invite & Manage Family Access'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
    );
  }

  String _formatDate(dynamic d) {
    if (d == null) return '';
    try {
      final dt = DateTime.parse(d.toString());
      return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year}';
    } catch (_) {
      return d.toString();
    }
  }

  Widget _buildInfoCard({required String title, required List<Widget> children}) {
    return ConsultCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }
}

class ProfileTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const ProfileTile({super.key, required this.icon, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _primaryColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: _primaryColor, size: 20)),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: GoogleFonts.manrope(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          Text(value, style: GoogleFonts.manrope(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
        ]),
      )
    ]);
  }
}
