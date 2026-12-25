import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../models/post_model.dart';
import '../../providers/news_provider.dart';
import '../../providers/home_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_error.dart';


class PollView extends StatefulWidget {
  final PostModel post;
  final ValueChanged<PostModel>? onVoted;
  const PollView({super.key, required this.post, this.onVoted});

  @override
  State<PollView> createState() => _PollViewState();
}

class _PollViewState extends State<PollView> {
  bool _isVoting = false;

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final options = post.pollOptions ?? [];
    if (options.isEmpty) return const SizedBox.shrink();

    final votesMap = post.pollVotes ?? {};
    final authUser = context.watch<AuthProvider>().currentUserModel;
    final currentUserIdStr = authUser?.id.toString();

    // Determine total votes and vote count for each index
    String? votedOptionIndexStr;
    int totalVotes = 0;
    final Map<String, int> optionVotesCount = {};

    votesMap.forEach((key, value) {
      if (value is List) {
        final count = value.length;
        optionVotesCount[key] = count;
        totalVotes += count;
        if (currentUserIdStr != null &&
            value.map((e) => e.toString()).contains(currentUserIdStr)) {
          votedOptionIndexStr = key;
        }
      }
    });

    final hasVoted = votedOptionIndexStr != null;

    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final question = isEnglish ? 'What do you think?' : 'आपकी क्या राय है?';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            post.isDraft
                ? (isEnglish ? 'Poll preview' : 'मतदान का पूर्वावलोकन')
                : question,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: ThemeConfig.textPrimary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          ...List.generate(options.length, (index) {
            final optionText = options[index];
            if (post.isDraft) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${index + 1}. $optionText'),
              );
            }
            final optionIdxStr = index.toString();
            final optionVotes = optionVotesCount[optionIdxStr] ?? 0;
            final double percentage =
                totalVotes > 0 ? (optionVotes / totalVotes) : 0.0;
            final isUserChoice = votedOptionIndexStr == optionIdxStr;

            if (hasVoted) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              if (isUserChoice) ...[
                                const Icon(
                                  Icons.check_circle,
                                  color: ThemeConfig.primary,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  optionText,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: isUserChoice
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: ThemeConfig.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(percentage * 100).toStringAsFixed(0)}% ($optionVotes)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isUserChoice
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: ThemeConfig.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: percentage,
                        backgroundColor: Colors.orange.shade50.withOpacity(0.5),
                        valueColor: AlwaysStoppedAnimation<Color>(ThemeConfig.primary),
                        minHeight: 5,
                      ),
                    ),
                  ],
                ),
              );
            } else {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: InkWell(
                  onTap: _isVoting
                      ? null
                      : () async {
                          final uid = authUser?.uid;
                          final auth = context.read<AuthProvider>();
                          if (uid == null || auth.firebaseUser?.uid != uid) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isEnglish ? 'Sign in to vote.' : 'वोट करने के लिए लॉगिन आवश्यक है।',
                                ),
                                backgroundColor: ThemeConfig.error,
                              ),
                            );
                            return;
                          }
                          final messenger = ScaffoldMessenger.of(context);
                          setState(() => _isVoting = true);
                          
                          final newsProvider = context.read<NewsProvider>();
                          final homeProvider = context.read<HomeProvider>();
                          
                          final onVoted = widget.onVoted;
                          Object? voteError;
                          final updatedPost = await newsProvider.votePoll(
                            post.id,
                            index,
                            expectedUid: uid,
                            onError: (error) => voteError = error,
                          );
                          if (mounted) setState(() => _isVoting = false);
                          if (auth.firebaseUser?.uid != uid) return;
                          if (updatedPost != null) {
                            homeProvider.updatePollLocally(updatedPost);
                            onVoted?.call(updatedPost);
                          }
                          
                          if (!mounted) return;
                          
                          if (updatedPost != null) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  isEnglish ? 'Vote recorded.' : 'आपका मत सफलतापूर्वक दर्ज हुआ।',
                                ),
                                backgroundColor: ThemeConfig.success,
                                duration: const Duration(seconds: 1),
                              ),
                            );
                          } else {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  (voteError == null ? null : apiFailureText(this.context, voteError!)) ??
                                      (isEnglish ? 'Could not record your vote.' : 'मत दर्ज करने में त्रुटि।'),
                                ),
                                backgroundColor: ThemeConfig.error,
                              ),
                            );
                          }
                        },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.radio_button_unchecked_outlined,
                          size: 18,
                          color: ThemeConfig.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            optionText,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: ThemeConfig.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
          }),
          const SizedBox(height: 8),
          Text(
            isEnglish ? 'Total votes: $totalVotes' : 'कुल वोट: $totalVotes',
            style: const TextStyle(
              fontSize: 11,
              color: ThemeConfig.textHint,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
