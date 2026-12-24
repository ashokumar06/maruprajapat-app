import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../views/home/admin_approvals_screen.dart';
import '../views/home/notice_detail_screen.dart';
import '../views/home/notices_screen.dart';
import '../views/home/schemes_screen.dart';
import '../views/home/scholarship_applications_screen.dart';
import '../views/honours/admin_honours_screen.dart';
import '../views/news/post_detail_screen.dart';
import '../views/profile/content_reports_screen.dart';
import '../views/profile/my_applications_screen.dart';
import '../views/profile/my_businesses_screen.dart';
import '../views/profile/pending_businesses_screen.dart';
import '../views/blood/blood_requests_screen.dart';
import '../views/forms/form_detail_screen.dart';
import '../views/forms/forms_screen.dart';
import '../views/forms/form_responses_screen.dart';
import '../views/home/complaints_screen.dart';
import '../views/home/complaint_detail_screen.dart';
import '../models/event_model.dart';
import '../views/home/event_details_screen.dart';
import '../views/home/events_screen.dart';
import 'api_client.dart';
import '../views/home/community_screen.dart';
import '../views/home/community_details_screen.dart';
import '../views/home/community_groups_tab.dart';

/// Maps a push/feed `data` payload to its target screen; null if unknown.
Widget? routeForPayload(Map<String, dynamic>? data) {
  if (data == null) return null;
  Widget? target;
  switch (data['type']) {
    case 'scholarship_status':
      target = const MyApplicationsScreen();
    case 'notice':
      final noticeId =
          int.tryParse('${data['notice_id'] ?? data['id'] ?? ''}');
      target = noticeId == null
          ? const NoticesScreen()
          : NoticeDetailScreen(noticeId: noticeId);
    case 'scholarship':
      final id = int.tryParse('${data['scholarship_id'] ?? data['id'] ?? ''}');
      target = SchemesScreen(focusScholarshipId: id);
    case 'membership_status':
      target = const MyApplicationsScreen();
    case 'blood_request':
      target = const BloodRequestsScreen();
    case 'post':
      final postId = int.tryParse('${data['post_id'] ?? data['id'] ?? ''}');
      if (postId != null) target = PostDetailScreen(postId: postId);
    case 'admin_form_response':
      final id = int.tryParse('${data['form_id']}');
      if (id == null || id <= 0) return null;
      target = FormResponsesScreen(
        formId: id,
        title: data['title']?.toString() ?? 'फ़ॉर्म',
      );
    case 'form':
      final formId = int.tryParse('${data['form_id'] ?? data['id'] ?? ''}');
      final title = '${data['title'] ?? ''}'.trim();
      target = formId == null
          ? const FormsScreen()
          : FormDetailScreen(
              formId: formId, title: title.isEmpty ? 'फॉर्म' : title);
    case 'complaint_status' || 'admin_complaint':
      final complaintId =
          int.tryParse('${data['complaint_id'] ?? data['id'] ?? ''}');
      target = complaintId == null || complaintId <= 0
          ? const ComplaintsScreen()
          : ComplaintDetailScreen(complaintId: complaintId);
    case 'honour_status':
      // My honours list lives in MyApplicationsScreen.
      target = const MyApplicationsScreen();
    case 'business_approved' || 'business_rejected':
      target = const MyBusinessesScreen();
    case 'event':
      final eventId = int.tryParse('${data['event_id'] ?? data['id'] ?? ''}');
      target = eventId == null
          ? const EventsScreen()
          : _EventPushLoader(eventId: eventId);
    case 'community':
      final communityId =
          int.tryParse('${data['community_id'] ?? data['id'] ?? ''}');
      target = communityId == null
          ? const CommunityScreen()
          : CommunityDetailsScreen(communityId: communityId);
    case 'community_status':
      final communityId =
          int.tryParse('${data['community_id'] ?? data['id'] ?? ''}');
      // Rejected requests remove the membership or community; open the list.
      target = communityId == null || data['status'] != 'approved'
          ? const CommunityScreen()
          : CommunityDetailsScreen(communityId: communityId);
    case 'content_report':
      // Sent to admins only; backend guards the reports API.
      target = const ContentReportsScreen();
    // Admin-only queue alerts for new pending work.
    case 'admin_membership':
      target = const AdminApprovalsScreen();
    case 'admin_business':
      target = const PendingBusinessesScreen();
    case 'admin_scholarship_application':
      final scholarshipId = int.tryParse('${data['scholarship_id'] ?? ''}');
      if (scholarshipId != null) {
        target = ScholarshipApplicationsScreen(
          scholarshipId: scholarshipId,
          title: '${data['scholarship_title'] ?? ''}',
        );
      }
    case 'admin_honour':
      target = const AdminHonoursScreen();
    case 'admin_community':
      target = const CommunityGroupsTab(openRequests: true);
  }
  return target;
}

/// Fetches an event by id, then shows its details; falls back to the list.
class _EventPushLoader extends StatefulWidget {
  final int eventId;
  const _EventPushLoader({required this.eventId});

  @override
  State<_EventPushLoader> createState() => _EventPushLoaderState();
}

class _EventPushLoaderState extends State<_EventPushLoader> {
  late final Future<EventModel?> _future = _load();

  Future<EventModel?> _load() async {
    try {
      final res = await ApiClient().dio.get('/api/v1/events/${widget.eventId}');
      final body = res.data;
      if (body is Map<String, dynamic>) return EventModel.fromJson(body);
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) rethrow;
    } catch (_) {
      // Fall back to the list for malformed responses.
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EventModel?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          const title = 'कार्यक्रम';
          final height = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
          return Scaffold(
            appBar: AppBar(
              toolbarHeight: height < kToolbarHeight ? kToolbarHeight : height,
              title: const Tooltip(
                message: title,
                excludeFromSemantics: true,
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            body: const Center(child: Text('यह कार्यक्रम अब उपलब्ध नहीं है।')),
          );
        }
        final event = snap.data;
        return event == null
            ? const EventsScreen()
            : EventDetailsScreen(event: event);
      },
    );
  }
}
