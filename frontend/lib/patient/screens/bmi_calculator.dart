import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:numberpicker/numberpicker.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/consultone_ui.dart';


class BMICalculator extends StatefulWidget {
  final bool embedded;
  const BMICalculator({super.key, this.embedded = false});

  @override
  State<BMICalculator> createState() => _BMICalculatorState();
}

class _BMICalculatorState extends State<BMICalculator> {
  final TextEditingController heightController = TextEditingController(text: '170');
  final TextEditingController weightController = TextEditingController(text: '70');
  //final double bmi;
  bool ispressed = false;

  @override
  void dispose() {
    heightController.dispose();
    weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryColor = AppColors.brandPrimary;

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: SafeArea(
        child: SingleChildScrollView(
          child: ConsultMaxWidthContainer(
            maxWidth: 720,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!widget.embedded) ...[
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    child: const FaIcon(FontAwesomeIcons.arrowLeft,
                        color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 12.0),
                ],
                Text(
                  'BMI Calculator',
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4.0),
                Text(
                  'Calculate your Body Mass Index',
                  style: GoogleFonts.manrope(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 20.0),
                ConsultCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Height (cm)',
                        style: GoogleFonts.manrope(
                          color: primaryColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10.0),
                      NumberPicker(
                        minValue: 50,
                        maxValue: 250,
                        value: heightController.text.isEmpty
                            ? 170
                            : int.parse(heightController.text),
                        itemHeight: 56,
                        axis: Axis.horizontal,
                        selectedTextStyle: GoogleFonts.poppins(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                        textStyle: GoogleFonts.manrope(
                          fontSize: 15,
                          color: AppColors.textMuted,
                        ),
                        onChanged: (value) {
                          setState(() {
                            heightController.text = value.toString();
                          });
                        },
                      ),
                      const SizedBox(height: 18.0),
                      Text(
                        'Weight (kg)',
                        style: GoogleFonts.manrope(
                          color: primaryColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10.0),
                      NumberPicker(
                        minValue: 20,
                        maxValue: 200,
                        value: weightController.text.isEmpty
                            ? 70
                            : int.parse(weightController.text),
                        itemHeight: 56,
                        axis: Axis.horizontal,
                        selectedTextStyle: GoogleFonts.poppins(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                        textStyle: GoogleFonts.manrope(
                          fontSize: 15,
                          color: AppColors.textMuted,
                        ),
                        onChanged: (value) {
                          setState(() {
                            weightController.text = value.toString();
                          });
                        },
                      ),
                      const SizedBox(height: 22.0),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() {
                              ispressed = true;
                            });
                          },
                          child: Text(
                            'CALCULATE BMI',
                            style: GoogleFonts.manrope(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24.0),
                if (ispressed &&
                    heightController.text.isNotEmpty &&
                    weightController.text.isNotEmpty)
                  _buildResultCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultCard() {
    final double bmiValue = double.parse(weightController.text) /
        ((double.parse(heightController.text) / 100) * (double.parse(heightController.text) / 100));

    Color bmiColor;
    String bmiCategory;
    FaIconData bmiIcon;

    if (bmiValue < 18.5) {
      bmiColor = Colors.blue;
      bmiCategory = 'Underweight';
      bmiIcon = FontAwesomeIcons.faceGrinBeamSweat;
    } else if (bmiValue < 25) {
      bmiColor = Colors.green;
      bmiCategory = 'Normal Weight';
      bmiIcon = FontAwesomeIcons.faceSmileBeam;
    } else if (bmiValue < 30) {
      bmiColor = Colors.orange;
      bmiCategory = 'Overweight';
      bmiIcon = FontAwesomeIcons.faceMeh;
    } else {
      bmiColor = Colors.red;
      bmiCategory = 'Obese';
      bmiIcon = FontAwesomeIcons.faceFrown;
    }

    return ConsultCard(
      padding: const EdgeInsets.all(22.0),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: bmiColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: FaIcon(
              bmiIcon,
              size: 36,
              color: bmiColor,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Your BMI',
            style: GoogleFonts.manrope(
              color: AppColors.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            bmiValue.toStringAsFixed(1),
            style: GoogleFonts.poppins(
              color: AppColors.textPrimary,
              fontSize: 44,
              fontWeight: FontWeight.bold,
              height: 1,
            ),
          ),
          const SizedBox(height: 12),
          ConsultStatusBadge(
            label: bmiCategory.toUpperCase(),
            color: bmiColor,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.bgInput,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BMI Categories',
                  style: GoogleFonts.poppins(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                _buildCategoryRow(AppColors.statusInfo, 'Underweight', '< 18.5'),
                _buildCategoryRow(AppColors.statusSuccess, 'Normal', '18.5 - 24.9'),
                _buildCategoryRow(AppColors.statusWarning, 'Overweight', '25 - 29.9'),
                _buildCategoryRow(AppColors.statusDanger, 'Obese', '≥ 30'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryRow(Color color, String category, String range) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              category,
              style: GoogleFonts.manrope(
                color: Colors.grey[300],
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Text(
            range,
            style: GoogleFonts.manrope(
              color: Colors.grey[400],
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
