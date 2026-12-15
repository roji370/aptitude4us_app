import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../services/auth_service.dart';
import '../models/user_model.dart';
import '../utils/app_colors.dart';
import '../utils/logger.dart';
import '../utils/responsive_helper.dart';
import '../ui/a4u_theme.dart';

/// Settings screen with password change and account management features
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = ResponsiveHelper.isTablet(context);

    return Scaffold(
      backgroundColor: A4UColors.bg,
      body: Column(
        children: [
          A4UNavyHeader(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Row(
              children: [
                A4USquareButton.back(
                  dark: true,
                  outlined: false,
                  onTap: () => Navigator.maybePop(context),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text('Settings',
                      style: A4UText.heading(22, color: Colors.white)),
                ),
              ],
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isTablet ? 32.0 : 20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildUserInfo(),
                    const SizedBox(height: 20),
                    _buildPasswordSection(),
                    const SizedBox(height: 20),
                    _buildAccountSection(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: A4UColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: A4UShadows.card,
      );

  InputDecoration _fieldDecoration(String label, IconData icon, Widget suffix) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      labelStyle: A4UText.body(14, color: A4UColors.muted),
      prefixIcon: Icon(icon, color: A4UColors.muted, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: A4UColors.fill,
      border: border(A4UColors.border),
      enabledBorder: border(A4UColors.border),
      focusedBorder: border(A4UColors.teal, 1.5),
      errorBorder: border(A4UColors.redInk),
      focusedErrorBorder: border(A4UColors.redInk, 1.5),
    );
  }

  Widget _buildUserInfo() {
    return Consumer<AuthService>(
      builder: (context, authService, child) {
        return FutureBuilder<UserModel?>(
          future: authService.getUserData(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: _cardDecoration(),
                child: const Center(child: CircularProgressIndicator(color: A4UColors.teal)),
              );
            }

            final userData = snapshot.data;
            final user = authService.currentUser;
            final infoRows = <(String, String)>[
              ('Email', user?.email ?? 'Not available'),
              if (userData?.mobile != null && userData!.mobile!.isNotEmpty)
                ('Mobile', userData.mobile!),
              if (userData?.dateOfJoining != null)
                (
                  'Date of Joining',
                  DateFormat('MMM dd, yyyy').format(userData!.dateOfJoining!),
                ),
              if (userData?.examDate != null)
                (
                  'Exam Date',
                  DateFormat('MMM dd, yyyy').format(userData!.examDate!),
                ),
              if (userData?.subscriptionPeriod != null &&
                  userData!.subscriptionPeriod!.isNotEmpty)
                ('Subscription Period', userData.subscriptionPeriod!),
            ];

            return Container(
              padding: const EdgeInsets.all(20),
              decoration: _cardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Profile Information', style: A4UText.heading(18)),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, color: A4UColors.navy),
                        tooltip: 'Edit Profile',
                        onPressed: () async {
                          // Navigate to profile edit and refresh when returning
                          await Navigator.pushNamed(context, '/profile-completion');
                          // Trigger rebuild to fetch fresh data
                          if (mounted) {
                            setState(() {});
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Profile Photo
                  if (userData?.photoUrl != null && userData!.photoUrl!.isNotEmpty)
                    Center(
                      child: CircleAvatar(
                        radius: 50,
                        backgroundImage: NetworkImage(userData.photoUrl!),
                        onBackgroundImageError: (exception, stackTrace) {
                          Logger.e('Error loading profile photo: $exception');
                        },
                        child: userData.photoUrl!.isEmpty
                            ? Icon(Icons.person, size: 50, color: AppColors.onSurface.withOpacity(0.5))
                            : null,
                      ),
                    )
                  else
                    Center(
                      child: CircleAvatar(
                        radius: 50,
                        backgroundColor: A4UColors.tealSoft,
                        child: const Icon(Icons.person, size: 50, color: A4UColors.tealText),
                      ),
                    ),
                  const SizedBox(height: 20),

                  for (int i = 0; i < infoRows.length; i++) ...[
                    Padding(
                      padding: EdgeInsets.only(
                        top: i == 0 ? 0 : 12,
                        bottom: i == infoRows.length - 1 ? 0 : 12,
                      ),
                      child: _buildInfoRow(infoRows[i].$1, infoRows[i].$2),
                    ),
                    if (i < infoRows.length - 1)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: A4UColors.borderSoft,
                      ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: A4UText.body(13, color: A4UColors.muted, weight: FontWeight.w500),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: A4UText.body(14, color: A4UColors.navy, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Change Password', style: A4UText.heading(18)),
            const SizedBox(height: 16),
            Text(
              'Enter your current password and choose a new one.',
              style: A4UText.body(14, color: A4UColors.muted),
            ),
            const SizedBox(height: 20),

            // Current Password
            TextFormField(
              controller: _currentPasswordController,
              obscureText: !_showCurrentPassword,
              decoration: _fieldDecoration('Current Password', Icons.lock_outline, IconButton(
                  icon: Icon(_showCurrentPassword ? Icons.visibility_off : Icons.visibility, color: A4UColors.muted),
                  onPressed: () {
                    setState(() {
                      _showCurrentPassword = !_showCurrentPassword;
                    });
                  },
                )),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter your current password';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // New Password
            TextFormField(
              controller: _newPasswordController,
              obscureText: !_showNewPassword,
              decoration: _fieldDecoration('New Password', Icons.lock, IconButton(
                  icon: Icon(_showNewPassword ? Icons.visibility_off : Icons.visibility, color: A4UColors.muted),
                  onPressed: () {
                    setState(() {
                      _showNewPassword = !_showNewPassword;
                    });
                  },
                )),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter a new password';
                }
                if (value.length < 6) {
                  return 'Password must be at least 6 characters long';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Confirm New Password
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: !_showConfirmPassword,
              decoration: _fieldDecoration('Confirm New Password', Icons.lock, IconButton(
                  icon: Icon(_showConfirmPassword ? Icons.visibility_off : Icons.visibility, color: A4UColors.muted),
                  onPressed: () {
                    setState(() {
                      _showConfirmPassword = !_showConfirmPassword;
                    });
                  },
                )),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please confirm your new password';
                }
                if (value != _newPasswordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),

            // Change Password Button
            _isLoading
                ? const SizedBox(
                    height: 56,
                    child: Center(
                      child: SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: A4UColors.teal,
                        ),
                      ),
                    ),
                  )
                : A4UButton(
                    label: 'Change Password',
                    onPressed: _changePassword,
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Account Actions', style: A4UText.heading(18)),
          const SizedBox(height: 16),

          // Refresh Token Button
          A4UTappable(
            onTap: _refreshAccountData,
            radius: 16,
            color: A4UColors.fill,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const A4UIconTile(
                  icon: Icons.refresh_rounded,
                  size: 40,
                  radius: 12,
                  background: A4UColors.tealSoft,
                  foreground: A4UColors.tealText,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Refresh Account Data',
                          style: A4UText.body(15, weight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('Update your account information',
                          style: A4UText.body(13, color: A4UColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Sign out removed as per requirements
        ],
      ),
    );
  }

  Future<void> _changePassword() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);

      await authService.changePassword(
        _currentPasswordController.text,
        _newPasswordController.text,
      );

      if (mounted) {
        // Clear form
        _currentPasswordController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();

        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Password changed successfully!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );

        Logger.i('✅ Password changed successfully');
      }
    } catch (e) {
      Logger.e('❌ Error changing password: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _refreshAccountData() async {
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      await authService.forceTokenRefresh();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Account data refreshed'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    } catch (e) {
      Logger.e('❌ Error refreshing account data: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error refreshing data: ${e.toString()}'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    }
  }

  Future<void> _signOut() async {
    // Show confirmation dialog
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Sign Out'),
            content: const Text('Are you sure you want to sign out?'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Sign Out'),
              ),
            ],
          ),
    );

    if (shouldSignOut == true && mounted) {
      try {
        final authService = Provider.of<AuthService>(context, listen: false);
        await authService.signOut();

        // Navigate to login screen
        if (mounted) {
          Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/login', (route) => false);
        }
      } catch (e) {
        Logger.e('❌ Error signing out: $e');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error signing out: ${e.toString()}'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );
        }
      }
    }
  }
}
