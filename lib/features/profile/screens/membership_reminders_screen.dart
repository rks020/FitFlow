import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/membership_utils.dart';
import '../../../data/repositories/member_repository.dart';
import '../../../shared/widgets/ambient_background.dart';
import '../../../shared/widgets/custom_snackbar.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../members/screens/member_detail_screen.dart';

/// Bildirim günlerinin seçildiği ve üyeliği bitmek üzere olanların listelendiği ekran.
class MembershipRemindersScreen extends StatefulWidget {
  const MembershipRemindersScreen({super.key});

  @override
  State<MembershipRemindersScreen> createState() => _MembershipRemindersScreenState();
}

class _MembershipRemindersScreenState extends State<MembershipRemindersScreen> {
  static const _listWindowDays = 30;

  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _hasError = false;
  bool _isSaving = false;
  int? _startDay; // null = bildirim kapalı
  List<Map<String, dynamic>> _members = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final userId = _supabase.auth.currentUser!.id;
      final profile = await _supabase
          .from('profiles')
          .select('organization_id, role, membership_reminder_days')
          .eq('id', userId)
          .single();

      final now = DateTime.now();
      var query = _supabase
          .from('members')
          .select('id, name, membership_end_date')
          .eq('organization_id', profile['organization_id'])
          .eq('is_active', true)
          .lte(
            'membership_end_date',
            MembershipUtils.toDbDate(
                DateTime(now.year, now.month, now.day + _listWindowDays))!,
          );
      if (profile['role'] == 'trainer') {
        query = query.eq('trainer_id', userId);
      }
      final members = await query.order('membership_end_date', ascending: true);

      if (!mounted) return;
      setState(() {
        final days = List<int>.from(
          profile['membership_reminder_days'] as List? ??
              MembershipUtils.defaultReminderDays,
        )..sort();
        // En büyük değer hatırlatmaların başladığı gündür
        _startDay = days.isEmpty ? null : days.last;
        _members = List<Map<String, dynamic>>.from(members);
        _isLoading = false;
        _hasError = false;
      });
    } catch (e) {
      debugPrint('Error loading membership reminders: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  Future<void> _selectDay(int day) async {
    if (_isSaving) return;
    final previous = _startDay;
    final updated = previous == day ? null : day;

    setState(() {
      _startDay = updated;
      _isSaving = true;
    });

    try {
      await _supabase
          .from('profiles')
          .update({'membership_reminder_days': [if (updated != null) updated]})
          .eq('id', _supabase.auth.currentUser!.id)
          .select('id')
          .single();
    } catch (e) {
      debugPrint('Error saving reminder days: $e');
      if (mounted) {
        setState(() => _startDay = previous);
        CustomSnackBar.showError(context, 'Bildirim günleri kaydedilemedi');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openMember(String id) async {
    try {
      final member = await MemberRepository().getById(id);
      if (member == null || !mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MemberDetailScreen(member: member)),
      );
      _load();
    } catch (e) {
      if (mounted) CustomSnackBar.showError(context, 'Üye bilgisi yüklenemedi');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Üyelik Bitiş Bildirimleri'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          color: AppColors.primaryYellow,
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: AmbientBackground(
        child: SafeArea(child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primaryYellow),
      );
    }
    if (_hasError) {
      return Center(
        child: TextButton(
          onPressed: () {
            setState(() => _isLoading = true);
            _load();
          },
          child: const Text('Yüklenemedi. Tekrar dene'),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primaryYellow,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bildirimler ne zaman başlasın?', style: AppTextStyles.headline),
                const SizedBox(height: 6),
                Text(
                  'Seçtiğiniz günden bitiş gününe kadar her gün 10:00\'da bir bildirim gelir. Seçili güne tekrar dokunursanız bildirimler kapanır.',
                  style: AppTextStyles.caption1.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: MembershipUtils.reminderDayOptions.map((day) {
                    final selected = _startDay == day;
                    return FilterChip(
                      label: Text(MembershipUtils.reminderDayLabel(day)),
                      selected: selected,
                      showCheckmark: false,
                      backgroundColor: AppColors.surfaceDark,
                      selectedColor: AppColors.primaryYellow,
                      side: const BorderSide(color: AppColors.glassBorder),
                      labelStyle: AppTextStyles.caption1.copyWith(
                        color: selected ? Colors.black : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => _selectDay(day),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('Üyeliği Bitenler ve Yaklaşanlar', style: AppTextStyles.title3),
          const SizedBox(height: 12),
          if (_members.isEmpty)
            Text(
              'Önümüzdeki $_listWindowDays gün içinde üyeliği biten üye yok.',
              style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
            )
          else
            ..._members.map(_buildMemberCard),
        ],
      ),
    );
  }

  Widget _buildMemberCard(Map<String, dynamic> m) {
    final endDate = DateTime.parse(m['membership_end_date'] as String);
    final color = MembershipUtils.statusColor(endDate);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        onTap: () => _openMember(m['id'] as String),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.event_busy_rounded, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m['name'] as String? ?? 'İsimsiz', style: AppTextStyles.headline),
                  const SizedBox(height: 4),
                  Text(
                    '${MembershipUtils.statusText(endDate)} (${MembershipUtils.format(endDate)})',
                    style: AppTextStyles.caption1.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
