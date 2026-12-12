import 'package:flutter/material.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/utils/file_upload_helper.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:frontend/config/app_config.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'package:frontend/patient/screens/patient_consultation_chat_screen.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

/// Consultation form scaffold: Normal | Emergency with name, email, phone, age, description, prescription upload.
/// [doctorId] is required for backend. [doctorName] and [doctorSpeciality] are for display.
class ConsultationFormPage extends StatefulWidget {
  final String doctorId;
  final String doctorName;
  final String doctorSpeciality;
  /// Consultation fee in INR. If 0 the payment button is hidden.
  final int fee;

  const ConsultationFormPage({
    super.key,
    required this.doctorId,
    this.doctorName = 'Doctor',
    this.doctorSpeciality = 'General',
    this.fee = 0,
  });

  @override
  State<ConsultationFormPage> createState() => _ConsultationFormPageState();
}

class _ConsultationFormPageState extends State<ConsultationFormPage> {
  static const Color primaryColor = AppColors.brandPrimary;
  static const Color darkBg = AppColors.bgPrimary;
  static const Color surface = AppColors.bgSurface;
  static const Color kEmergency = AppColors.statusDanger;
  static const Color kNormal = AppColors.statusSuccess;

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  bool _isEmergency = false;
  String _gender = 'Male';
  bool _isSubmitting = false;
  bool _isPaymentProcessing = false;
  bool _paymentDone = false;
  String? _orderId; // Razorpay order_id from backend
  String? _pickedFileName;
  List<int>? _pickedFileBytes;

  final ApiService _api = ApiService();
  late final Razorpay _razorpay;
  Map<String, dynamic>? _patientProfile;
  int _walletBalance = 0;
  bool _walletLoading = true;

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    _loadPatientProfile();
  }

  @override
  void dispose() {
    _razorpay.clear();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _ageCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPatientProfile() async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) return;
      final res = await _api.get('/patient/profile', token: token);
      final p = res['fullPatientInfo'] as Map<String, dynamic>?;
      if (p != null) {
        if (mounted) setState(() {
          _patientProfile = p;
          _walletBalance = ((p['balance'] ?? 0) as num).toInt();
          _walletLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _walletLoading = false);
    }
  }

  Future<void> _payWithWallet() async {
    if (_patientProfile == null) return;
    try {
      final token = await TokenStorage.getToken();
      final res = await _api.post('/payment/pay-with-wallet', {'patientId': _patientProfile!['_id'], 'fee': widget.fee}, token: token);
      if (res['success'] == true) {
        final newBal = (res['balance'] as num?)?.toInt() ?? _walletBalance - widget.fee;
        if (mounted) setState(() {
          _walletBalance = newBal;
          _paymentDone = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paid using wallet')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Wallet payment failed')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Wallet payment error: $e')));
    }
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) async {
    if (!mounted) return;
    // Verify payment on backend
    try {
      final token = await TokenStorage.getToken();
      final verifyRes = await _api.post(
        '/payment/verify',
        {
          'rzO_ID': _orderId ?? '',
          'rzP_ID': response.paymentId ?? '',
          'rzSign': response.signature ?? '',
        },
        token: token,
      );
      final success = verifyRes['success'] == true;
      if (mounted) {
        setState(() => _paymentDone = success);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? 'Payment verified! ID: ${response.paymentId}'
                : 'Payment verification failed — contact support'),
            backgroundColor: success ? Colors.green.shade700 : Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _paymentDone = true); // mark done even if verify call fails
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Payment received (ID: ${response.paymentId}), but verification failed: $e'),
            backgroundColor: Colors.orange.shade700,
          ),
        );
      }
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Payment failed: ${response.message ?? "Unknown error"}'),
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('External wallet selected: ${response.walletName}')),
    );
  }

  Future<void> _initiatePayment() async {
    if (_isPaymentProcessing) return;
    if (mounted) setState(() => _isPaymentProcessing = true);
    try {
      final token = await TokenStorage.getToken();
      // Step 1: Create order on backend
      final orderRes = await _api.post('/payment', {'fees': widget.fee}, token: token);
      if (orderRes['success'] != true) {
        _showError(orderRes['error']?.toString() ?? 'Could not create payment order. Try again.');
        return;
      }
      final order = orderRes['order'] as Map<String, dynamic>?;
      final orderId = order?['id'] as String?;
      if (orderId == null || orderId.isEmpty) {
        // Show raw response for debugging
        _showError('No order ID from server. Raw: ${orderRes.toString()}');
        return;
      }
      final serverKey = (orderRes['key_id'] as String?)?.trim();
      final resolvedKey = (serverKey != null && serverKey.isNotEmpty)
          ? serverKey
          : AppConfig.razorpayKeyId;
      if (resolvedKey.isEmpty) {
        _showError('Razorpay Key ID is not configured on the server.');
        return;
      }
      _orderId = orderId;

      // Step 2: Open Razorpay checkout
      final options = <String, dynamic>{
        'key': resolvedKey,
        'order_id': orderId,
        'name': 'BitByBit Health',
        'description': 'Consultation with ${widget.doctorName} (${widget.doctorSpeciality})',
        'currency': 'INR',
        'prefill': {
          'contact': _phoneCtrl.text.trim(),
          'email': _emailCtrl.text.trim(),
        },
        'theme': {'color': '#1D1F8C'},
      };
      _razorpay.open(options);
    } catch (e) {
      _showError('Payment error: ${e.toString().replaceFirst("Exception: ", "")}');
    } finally {
      if (mounted) setState(() => _isPaymentProcessing = false);
    }
  }

  Future<void> _pickFile() async {
    try {
      final picked = await pickUploadFile(
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx'],
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedFileName = picked.fileName;
        _pickedFileBytes = picked.bytes;
      });
    } catch (e) {
      if (!mounted) return;
      _showError(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) {
        _showError('Please log in again.');
        setState(() => _isSubmitting = false);
        return;
      }

      final fields = <String, String>{
        'full_name': _nameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'contactNo': _phoneCtrl.text.trim(),
        'age': _ageCtrl.text.trim(),
        'gender': _gender,
        'Problem': _descriptionCtrl.text.trim(),
        'life_style': '',
        'type': _isEmergency ? 'emergency' : 'normal',
      };

      final res = await _api.postForm(
        '/patient/form/${widget.doctorId}',
        fields,
        token: token,
        fileBytes: _pickedFileBytes,
        fileName: _pickedFileName,
        fileFieldName: 'patientForm',
      );

      final consultation = res['consultation'] as Map<String, dynamic>?;
      final consultId = consultation?['_id'] as String?;
      if (consultId == null) {
        _showError('Invalid response from server.');
        setState(() => _isSubmitting = false);
        return;
      }

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PatientConsultationChatScreen(
            consultationId: consultId,
            doctorName: widget.doctorName,
            doctorSpeciality: widget.doctorSpeciality,
            isEmergency: _isEmergency,
          ),
        ),
      );
    } catch (e) {
      _showError(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: AppColors.bgSurface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.borderSubtle),
        ),
        title: Text(
          'Consultation Form',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Doctor info chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderSubtle),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x090F1E36),
                        blurRadius: 10,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person, color: AppColors.brandPrimary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.doctorName,
                              style: GoogleFonts.poppins(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              widget.doctorSpeciality,
                              style: GoogleFonts.manrope(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Normal / Emergency toggle
                Text(
                  'Type',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _TypeChip(
                        label: 'Normal',
                        icon: Icons.healing_rounded,
                        isSelected: !_isEmergency,
                        color: kNormal,
                        onTap: () => setState(() => _isEmergency = false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TypeChip(
                        label: 'Emergency',
                        icon: Icons.emergency_rounded,
                        isSelected: _isEmergency,
                        color: kEmergency,
                        enabled: widget.fee > 0,
                        onTap: () {
                          if (widget.fee == 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Emergency option is disabled for doctors offering free consultations')),
                            );
                            return;
                          }
                          setState(() => _isEmergency = true);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                _buildTextField(
                  controller: _nameCtrl,
                  label: 'Full Name',
                  hint: 'Enter your full name',
                  icon: Icons.person_outline,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _emailCtrl,
                  label: 'Email',
                  hint: 'Enter your email',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _phoneCtrl,
                  label: 'Phone',
                  hint: 'Enter your phone number',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _ageCtrl,
                  label: 'Age',
                  hint: 'Age',
                  icon: Icons.cake_outlined,
                  keyboardType: TextInputType.number,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 16),

                // Gender dropdown
                Text(
                  'Gender',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderStrong),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _gender,
                      isExpanded: true,
                      dropdownColor: AppColors.bgSurface,
                      style: GoogleFonts.manrope(color: AppColors.textPrimary),
                      items: ['Male', 'Female', 'Other']
                          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                          .toList(),
                      onChanged: (v) => setState(() => _gender = v ?? _gender),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                _buildTextField(
                  controller: _descriptionCtrl,
                  label: 'Description / Problem',
                  hint: 'Describe your condition or problem',
                  icon: Icons.description_outlined,
                  maxLines: 4,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 20),

                // Prescription upload
                Text(
                  'Previous prescription (optional)',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _pickFile,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: const BorderSide(color: primaryColor),
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  ),
                  icon: const Icon(Icons.upload_file),
                  label: Text(
                    _pickedFileName ?? 'Upload file (PDF, image, doc)',
                    style: GoogleFonts.manrope(fontSize: 14),
                  ),
                ),
                if (_pickedFileName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Selected: $_pickedFileName',
                      style: GoogleFonts.manrope(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 32),

                // Proceed to Payment button (only shown for paid consultations)
                if (widget.fee > 0) ...
                  [
                    // Wallet summary and wallet-pay option
                    if (!_walletLoading) Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(
                                'Wallet Balance',
                                style: GoogleFonts.manrope(color: AppColors.textSecondary),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '₹$_walletBalance',
                                style: GoogleFonts.poppins(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ]),
                            if (_walletBalance >= widget.fee && !_paymentDone)
                              ElevatedButton(
                                onPressed: _payWithWallet,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.brandPrimary,
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(
                                  'Pay with Wallet',
                                  style: GoogleFonts.manrope(color: Colors.white),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        // Disabled once payment is done
                        onPressed: (_isSubmitting || _isPaymentProcessing || _paymentDone) ? null : _initiatePayment,
                        icon: _paymentDone
                            ? const Icon(Icons.check_circle, color: Colors.white)
                            : const Icon(Icons.payment_rounded, color: Colors.white),
                        label: _isPaymentProcessing
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                _paymentDone ? 'Payment Done ✓' : 'Proceed to Payment  ₹${widget.fee}',
                                style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 15),
                              ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _paymentDone ? Colors.green.shade700 : const Color(0xFF2BB673),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    // For paid consultations, require payment first
                    onPressed: (_isSubmitting || (widget.fee > 0 && !_paymentDone)) ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            'Submit & Go to Chat',
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 16),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            color: AppColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: GoogleFonts.manrope(color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.manrope(color: AppColors.textMuted),
            prefixIcon: Icon(icon, color: AppColors.textMuted, size: 22),
            filled: true,
            fillColor: surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.borderStrong),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.borderStrong),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.brandPrimary, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.statusDanger),
            ),
          ),
          validator: validator,
        ),
      ],
    );
  }
}

class _TypeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  const _TypeChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.color,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = !enabled
        ? AppColors.bgSurfaceElevated
        : (isSelected ? color.withOpacity(0.12) : AppColors.bgSurface);
    final borderColor = !enabled
        ? AppColors.borderSubtle
        : (isSelected ? color : AppColors.borderStrong);
    final iconColor = !enabled
        ? AppColors.textMuted
        : (isSelected ? color : AppColors.textSecondary);
    final textColor = !enabled
        ? AppColors.textMuted
        : (isSelected ? color : AppColors.textPrimary);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.poppins(
                  color: textColor,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
