import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_config.dart';
import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../providers/user_profile_provider.dart';

/// Help & Support Screen with Material 3 Dark Contact Form.
class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key});

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _contactDetailController;
  final _messageController = TextEditingController();

  String _contactMethod = 'Mail';
  String _reason = 'Syllabus Query';
  bool _isSubmitting = false;

  TextEditingController get _emailController => _contactDetailController;
  String get _selectedContactMethod => _contactMethod;
  String get _selectedReason => _reason;

  final List<String> _contactMethods = [
    'Mail',
    'Phone',
    'WhatsApp',
    'LinkedIn',
    'Instagram',
    'Facebook',
  ];

  final List<String> _reasons = [
    'Syllabus Query',
    'Technical Issue',
    'Feature Request',
    'General Feedback',
    'Other'
  ];

  late final TapGestureRecognizer _devRecognizer;

  @override
  void initState() {
    super.initState();
    _devRecognizer = TapGestureRecognizer()
      ..onTap = () async {
        final Uri url = Uri.parse('https://being-utso.github.io/');
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          await launchUrl(url, mode: LaunchMode.platformDefault);
        }
      };

    final profile = ref.read(userProfileProvider);
    _nameController = TextEditingController(text: profile.fullName);
    _contactDetailController = TextEditingController(
      text: profile.email,
    );
  }

  @override
  void dispose() {
    _devRecognizer.dispose();
    _nameController.dispose();
    _contactDetailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String _getDefaultValueForMethod(String method) {
    final profile = ref.read(userProfileProvider);
    switch (method) {
      case 'Mail':
        return profile.email;
      case 'Phone':
      case 'WhatsApp':
        return profile.phone;
      case 'LinkedIn':
        return 'https://linkedin.com/in/${profile.username}';
      case 'Instagram':
        return 'https://instagram.com/${profile.username}';
      case 'Facebook':
        return 'https://facebook.com/${profile.username}';
      default:
        return profile.email;
    }
  }

  String _getDynamicLabel(String method) {
    switch (method) {
      case 'Mail':
        return 'Email Address';
      case 'Phone':
      case 'WhatsApp':
        return 'Phone Number';
      case 'LinkedIn':
      case 'Instagram':
      case 'Facebook':
      default:
        return 'Profile Link';
    }
  }

  TextInputType _getDynamicKeyboardType(String method) {
    switch (method) {
      case 'Mail':
        return TextInputType.emailAddress;
      case 'Phone':
      case 'WhatsApp':
        return TextInputType.phone;
      case 'LinkedIn':
      case 'Instagram':
      case 'Facebook':
      default:
        return TextInputType.url;
    }
  }

  IconData _getDynamicIcon(String method) {
    switch (method) {
      case 'Mail':
        return Icons.email_outlined;
      case 'Phone':
        return Icons.phone_outlined;
      case 'WhatsApp':
        return Icons.chat_bubble_outline_rounded;
      case 'LinkedIn':
        return Icons.work_outline_rounded;
      case 'Instagram':
        return Icons.camera_alt_outlined;
      case 'Facebook':
        return Icons.public_rounded;
      default:
        return Icons.link_rounded;
    }
  }

  String _getDynamicHint(String method) {
    switch (method) {
      case 'Mail':
        return 'Enter your email address';
      case 'Phone':
      case 'WhatsApp':
        return 'Enter your phone number';
      case 'LinkedIn':
        return 'Enter your LinkedIn profile link';
      case 'Instagram':
        return 'Enter your Instagram profile link';
      case 'Facebook':
        return 'Enter your Facebook profile link';
      default:
        return 'Enter details';
    }
  }

  Future<void> _launchUrl(String urlString) async {
    try {
      final Uri url = Uri.parse(urlString);
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        if (!await launchUrl(url, mode: LaunchMode.platformDefault)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: const Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
                content: Text('Could not open link: $urlString'),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            content: Text('Error launching link: $e'),
          ),
        );
      }
    }
  }

  Future<void> _handleSendMessage() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please describe your query before sending.'),
          backgroundColor: Color(0xFFFF5964),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final response = await http.post(
        Uri.parse(AppConfig.supportContactUrl),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'preferred_contact': _selectedContactMethod,
          'reason': _selectedReason,
          'message': message,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        _messageController.clear();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Message sent successfully! We will get back to you soon.',
                style: GoogleFonts.plusJakartaSans(color: Colors.white),
              ),
              backgroundColor: const Color(0xFF06D6A0),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to send message. Please check your connection.',
              style: GoogleFonts.plusJakartaSans(color: Colors.white),
            ),
            backgroundColor: const Color(0xFFFF5964),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final recessedInput = isDark ? const Color(0xFF1B222C) : colors.recessed;

    final dynamicLabel = _getDynamicLabel(_contactMethod);
    final dynamicKeyboard = _getDynamicKeyboardType(_contactMethod);
    final dynamicIcon = _getDynamicIcon(_contactMethod);
    final dynamicHint = _getDynamicHint(_contactMethod);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: colors.textPrimary, size: 19),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Help & Support',
          style: GoogleFonts.plusJakartaSans(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.surfaceBorder),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 880;
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop ? 32 : 16,
              vertical: isDesktop ? 28 : 16,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Stitch Kicker + Title
                    Text(
                      'CHON-SUPPORT // DIRECT DISPATCH & KNOWLEDGE CENTER',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Help Center & Support',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: isDesktop ? 28 : 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Submit bug reports, syllabus queries, or feature ideas directly to the developer.',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: _buildContactFormCard(
                              colors: colors,
                              isDark: isDark,
                              recessedInput: recessedInput,
                              dynamicLabel: dynamicLabel,
                              dynamicKeyboard: dynamicKeyboard,
                              dynamicIcon: dynamicIcon,
                              dynamicHint: dynamicHint,
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildAITutorsSection(colors),
                                const SizedBox(height: 20),
                                _buildDeveloperAndDonateSection(colors, isDark),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildContactFormCard(
                            colors: colors,
                            isDark: isDark,
                            recessedInput: recessedInput,
                            dynamicLabel: dynamicLabel,
                            dynamicKeyboard: dynamicKeyboard,
                            dynamicIcon: dynamicIcon,
                            dynamicHint: dynamicHint,
                          ),
                          const SizedBox(height: 20),
                          _buildAITutorsSection(colors),
                          const SizedBox(height: 20),
                          _buildDeveloperAndDonateSection(colors, isDark),
                        ],
                      ),
                    const SizedBox(height: 36),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildContactFormCard({
    required ChondrobinduThemeColors colors,
    required bool isDark,
    required Color recessedInput,
    required String dynamicLabel,
    required TextInputType dynamicKeyboard,
    required IconData dynamicIcon,
    required String dynamicHint,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.support_agent_rounded, color: colors.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Direct Dispatch',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'We usually reply within 24 hours',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            _buildFieldTitle('Your Name', colors),
            const SizedBox(height: 6),
            TextFormField(
              controller: _nameController,
              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
              decoration: _stitchInputDecoration(
                hintText: 'Enter your name',
                prefixIcon: Icons.person_outline_rounded,
                colors: colors,
                recessedInput: recessedInput,
              ),
            ),
            const SizedBox(height: 16),

            _buildFieldTitle('Preferred Contact Method', colors),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _contactMethod,
              dropdownColor: colors.surface,
              isExpanded: true,
              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
              decoration: _stitchInputDecoration(
                hintText: 'Select method',
                prefixIcon: Icons.contact_mail_outlined,
                colors: colors,
                recessedInput: recessedInput,
              ),
              items: _contactMethods
                  .map((m) => DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _contactMethod = val;
                    _contactDetailController.text = _getDefaultValueForMethod(val);
                  });
                }
              },
            ),
            const SizedBox(height: 16),

            _buildFieldTitle(dynamicLabel, colors),
            const SizedBox(height: 6),
            TextFormField(
              controller: _contactDetailController,
              keyboardType: dynamicKeyboard,
              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
              decoration: _stitchInputDecoration(
                hintText: dynamicHint,
                prefixIcon: dynamicIcon,
                colors: colors,
                recessedInput: recessedInput,
              ),
            ),
            const SizedBox(height: 16),

            _buildFieldTitle('Reason for Contact', colors),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _reason,
              dropdownColor: colors.surface,
              isExpanded: true,
              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
              decoration: _stitchInputDecoration(
                hintText: 'Select reason',
                prefixIcon: Icons.category_outlined,
                colors: colors,
                recessedInput: recessedInput,
              ),
              items: _reasons
                  .map((r) => DropdownMenuItem(value: r, child: Text(r, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _reason = val);
              },
            ),
            const SizedBox(height: 16),

            _buildFieldTitle('Message / Details', colors),
            const SizedBox(height: 6),
            TextFormField(
              controller: _messageController,
              maxLines: 5,
              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
              decoration: _stitchInputDecoration(
                hintText: 'Describe your query, bug, or feature idea in detail...',
                prefixIcon: Icons.edit_note_rounded,
                colors: colors,
                recessedInput: recessedInput,
                alignTop: true,
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _handleSendMessage,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: _isSubmitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isSubmitting ? 'Sending...' : 'Send Message',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldTitle(String label, ChondrobinduThemeColors colors) {
    return Text(
      label.toUpperCase(),
      style: GoogleFonts.jetBrainsMono(
        color: colors.textMuted,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
      ),
    );
  }

  InputDecoration _stitchInputDecoration({
    required String hintText,
    required IconData prefixIcon,
    required ChondrobinduThemeColors colors,
    required Color recessedInput,
    bool alignTop = false,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
      filled: true,
      fillColor: recessedInput,
      prefixIcon: alignTop
          ? Padding(
              padding: const EdgeInsets.only(bottom: 72),
              child: Icon(prefixIcon, color: colors.primary, size: 18),
            )
          : Icon(prefixIcon, color: colors.primary, size: 18),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.surfaceBorder, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.surfaceBorder, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.primary, width: 1.4),
      ),
    );
  }

  Widget _buildAITutorsSection(ChondrobinduThemeColors colors) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: colors.secondary, size: 19),
              const SizedBox(width: 8),
              Text(
                'AI Study Tutors',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Quick-launch external AI assistants for concept clarification.',
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.35,
            children: [
              _buildAITutorCard(
                name: 'Gemini',
                subtitle: 'Google Workspace',
                icon: Icons.auto_awesome_rounded,
                color: colors.primary,
                url: 'https://gemini.google.com',
                colors: colors,
              ),
              _buildAITutorCard(
                name: 'ChatGPT',
                subtitle: 'OpenAI GPT-4o',
                icon: Icons.bolt_rounded,
                color: colors.success,
                url: 'https://chat.openai.com',
                colors: colors,
              ),
              _buildAITutorCard(
                name: 'Claude',
                subtitle: 'Anthropic Sonnet',
                icon: Icons.psychology_rounded,
                color: colors.secondary,
                url: 'https://claude.ai',
                colors: colors,
              ),
              _buildAITutorCard(
                name: 'Perplexity',
                subtitle: 'Realtime Research',
                icon: Icons.travel_explore_rounded,
                color: colors.primary,
                url: 'https://www.perplexity.ai',
                colors: colors,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeveloperAndDonateSection(ChondrobinduThemeColors colors, bool isDark) {
    final innerBg = isDark ? const Color(0xFF1B222C) : colors.recessed;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DEVELOPER & COMMUNITY',
            style: GoogleFonts.jetBrainsMono(
              color: colors.secondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          RichText(
            text: TextSpan(
              style: GoogleFonts.plusJakartaSans(
                color: colors.textMuted,
                fontSize: 13,
                height: 1.45,
              ),
              children: [
                const TextSpan(text: 'Crafted by '),
                TextSpan(
                  text: 'Shahriyer Sayem (Utso)',
                  recognizer: _devRecognizer,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                  ),
                ),
                const TextSpan(text: ' — Dept. of EEE, BUET.'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: Icon(Icons.language_rounded, size: 15, color: colors.primary),
                label: Text('Website', style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 12)),
                backgroundColor: innerBg,
                side: BorderSide(color: colors.surfaceBorder),
                onPressed: () => _launchUrl('https://being-utso.github.io/'),
              ),
              ActionChip(
                avatar: Icon(Icons.volunteer_activism_rounded, size: 15, color: colors.secondary),
                label: Text('Support via bKash', style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 12)),
                backgroundColor: innerBg,
                side: BorderSide(color: colors.surfaceBorder),
                onPressed: () => _showBkashNagadDialog(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showBkashNagadDialog(BuildContext context) {
    const bkashNumber = AppConstants.donationBkashNumber;
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.surfaceBorder, width: 1),
        ),
        title: Row(
          children: [
            Icon(Icons.volunteer_activism_rounded, color: colors.secondary, size: 22),
            const SizedBox(width: 10),
            Text(
              'Donate via bKash',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You can send your support directly via Send Money (Personal):',
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            _buildDonationNumberTile(
              label: 'bKash Personal',
              number: bkashNumber,
              color: const Color(0xFFD82A74),
              ctx: ctx,
              colors: colors,
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            Text(
              'Thank you for supporting Chondrobindu!',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textMuted,
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Close', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDonationNumberTile({
    required String label,
    required String number,
    required Color color,
    required BuildContext ctx,
    required ChondrobinduThemeColors colors,
    required bool isDark,
  }) {
    final innerBg = isDark ? const Color(0xFF1B222C) : colors.recessed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: innerBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(color: color, fontSize: 11, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                number,
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          IconButton(
            icon: Icon(Icons.copy_rounded, color: colors.primary, size: 18),
            tooltip: 'Copy Number',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: number));
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  backgroundColor: colors.success,
                  behavior: SnackBarBehavior.floating,
                  content: Text('Copied $label number to clipboard!'),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAITutorCard({
    required String name,
    required String subtitle,
    required IconData icon,
    required Color color,
    required String url,
    required ChondrobinduThemeColors colors,
  }) {
    return Material(
      color: colors.recessed,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _launchUrl(url),
        splashColor: color.withValues(alpha: 0.15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.surfaceBorder, width: 1),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 10.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(Icons.open_in_new_rounded, color: colors.textMuted, size: 14),
            ],
          ),
        ),
      ),
    );
  }
}
