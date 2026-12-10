import 'package:flutter/material.dart';

import '../views/home/notice_detail_screen.dart';
import '../views/home/notices_screen.dart';
import '../views/home/schemes_screen.dart';
import '../views/news/post_detail_screen.dart';
import '../views/profile/content_reports_screen.dart';
import '../views/profile/my_applications_screen.dart';
import '../views/profile/my_businesses_screen.dart';
import '../views/blood/blood_requests_screen.dart';
import '../views/forms/forms_screen.dart';
import '../views/home/complaints_screen.dart';
import '../views/home/complaint_detail_screen.dart';
import '../views/home/events_screen.dart';
import '../views/home/community_screen.dart';
import '../views/home/community_details_screen.dart';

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
    case 'form':
      // FormDetailScreen needs a title the payload lacks; open the list.
      target = const FormsScreen();
    case 'complaint_status':
      final complaintId =
          int.tryParse('${data['complaint_id'] ?? data['id'] ?? ''}');
      target = complaintId == null
          ? const ComplaintsScreen()
          : ComplaintDetailScreen(complaintId: complaintId);
    case 'honour_status':
      // My honours list lives in MyApplicationsScreen.
      target = const MyApplicationsScreen();
    case 'business_approved' || 'business_rejected':
      target = const MyBusinessesScreen();
    case 'event':
      // EventDetailsScreen needs a full EventModel; open the list.
      target = const EventsScreen();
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
  }
  return target;
}
