import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/supabase_config.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';

/// Social Media Manager — the AI marketing staff drafts ready-to-post social
/// content daily (caption + hashtags + CTA + image brief). Review here, copy
/// the caption/hashtags, mark as posted once you've shared it, or generate a
/// fresh one on demand. (Auto-posting via a connected account is a later step.)
class AdminSocialMediaScreen extends ConsumerStatefulWidget {
  const AdminSocialMediaScreen({super.key});
  @override
  ConsumerState<AdminSocialMediaScreen> createState() => _State();
}

class _State extends ConsumerState<AdminSocialMediaScreen> {
  bool _busy = false;
  String _platform = 'all';

  Future<List<Map<String, dynamic>>> _fetch() async {
    final rows = await SupabaseConfig.client
        .from('social_posts')
        .select()
        .order('created_at', ascending: false)
        .limit(40);
    return (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final res = await SupabaseConfig.client.functions.invoke(
        'ai-banner-designer',
        body: {'mode': 'social_post', 'platform': _platform},
      );
      final data = res.data;
      if (data is Map && data['error'] != null) throw Exception(data['error']);
      if (mounted) {
        AppSnackbar.success(context, 'New post drafted below.');
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> p, String status) async {
    try {
      await SupabaseConfig.client.from('social_posts').update({
        'status': status,
        if (status == 'posted') 'posted_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', p['id']);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e.toString());
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    try {
      await SupabaseConfig.client.from('social_posts').delete().eq('id', p['id']);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e.toString());
    }
  }

  void _copy(String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    AppSnackbar.success(context, '$label copied');
  }

  String _hashtagsText(Map<String, dynamic> p) {
    final tags = (p['hashtags'] as List?)?.cast<dynamic>() ?? const [];
    return tags.map((t) => '#$t').join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Social Media Manager')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: AppTheme.primaryColor.withValues(alpha: 0.06),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'The AI drafts a ready-to-post caption, hashtags and an image brief. '
                  'Copy it and post to your socials, or generate a fresh one.',
                  style: TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _platform,
                      decoration: const InputDecoration(
                        labelText: 'Platform',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('All')),
                        DropdownMenuItem(value: 'instagram', child: Text('Instagram')),
                        DropdownMenuItem(value: 'facebook', child: Text('Facebook')),
                        DropdownMenuItem(value: 'twitter', child: Text('X / Twitter')),
                        DropdownMenuItem(value: 'tiktok', child: Text('TikTok')),
                      ],
                      onChanged: (v) => setState(() => _platform = v ?? 'all'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _generate,
                    icon: _busy
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Generate post'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                ]),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _fetch(),
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final posts = snap.data ?? const [];
                if (posts.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No posts yet — tap "Generate post".',
                          textAlign: TextAlign.center),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: posts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _postCard(posts[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _postCard(Map<String, dynamic> p) {
    final caption = (p['caption'] ?? '').toString();
    final cta = (p['cta'] ?? '').toString();
    final hashtags = _hashtagsText(p);
    final imgPrompt = (p['image_prompt'] ?? '').toString();
    final status = (p['status'] ?? 'draft').toString();
    final posted = status == 'posted';

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (posted ? Colors.green : AppTheme.primaryColor)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${(p['platform'] ?? 'all').toString().toUpperCase()} · ${status.toUpperCase()}',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: posted ? Colors.green.shade800 : AppTheme.primaryColor),
                ),
              ),
              const Spacer(),
              Text((p['for_date'] ?? '').toString(),
                  style: const TextStyle(fontSize: 11, color: Colors.black45)),
            ]),
            const SizedBox(height: 10),
            SelectableText(caption, style: const TextStyle(fontSize: 14)),
            if (cta.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('CTA: $cta',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
            if (hashtags.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(hashtags,
                  style: TextStyle(fontSize: 12.5, color: AppTheme.primaryColor)),
            ],
            if (imgPrompt.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('🎨 Image brief',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(imgPrompt, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ],
            const Divider(height: 22),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => _copy('Caption',
                      '$caption${hashtags.isNotEmpty ? '\n\n$hashtags' : ''}'),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy caption'),
                ),
                if (hashtags.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => _copy('Hashtags', hashtags),
                    icon: const Icon(Icons.tag_rounded, size: 16),
                    label: const Text('Copy tags'),
                  ),
                if (!posted)
                  TextButton.icon(
                    onPressed: () => _setStatus(p, 'posted'),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: const Text('Mark posted'),
                  ),
                TextButton.icon(
                  onPressed: () => _delete(p),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                  label: const Text('Delete', style: TextStyle(color: Colors.red)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
