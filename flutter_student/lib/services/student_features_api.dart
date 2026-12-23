import '../models/booking.dart';
import 'student_api.dart';

/// Reuses the same authenticated cookie/Origin client as booking.
class StudentFeaturesApi {
  StudentFeaturesApi(this.http);
  final HttpStudentApi http;
  Future<Json> profile() async => await http.request('/profile') as Json;
  Future<Json> saveProfile(String gender) async =>
      await http.request('/profile', method: 'PATCH', body: {'gender': gender})
          as Json;
  Future<Json?> savedRoute() async =>
      await http.request('/saved-route') as Json?;
  Future<Json> saveRoute(String variantId) async => await http.request(
    '/saved-route',
    method: 'PUT',
    body: {'variantId': variantId},
  ) as Json;
  Future<void> removeRoute() async =>
      http.request('/saved-route', method: 'DELETE');
  Future<Json> ready() async =>
      await http.request('/saved-route/ready') as Json;
  Future<List<Json>> complaints() async =>
      (await http.request('/complaints') as List).cast<Json>();
  Future<Json> complaint(String id) async =>
      await http.request('/complaints/${Uri.encodeComponent(id)}') as Json;
  Future<Json> submitComplaint(Json body) async =>
      await http.request('/complaints', body: body) as Json;
  Future<List<Json>> feedback(int page) async => (await http.request(
    '/feedback?limit=50&offset=${page * 50}',
    namespace: '/api',
  ) as List).cast<Json>();
  Future<Json> submitFeedback(Json body) async =>
      await http.request('/feedback', namespace: '/api', body: body) as Json;
  Future<List<Json>> notifications(int page) async => (await http.request(
    '/notifications?limit=50&offset=${page * 50}',
    namespace: '/api',
  ) as List).cast<Json>();
  Future<int> unread() async =>
      (await http.request(
            '/notifications/unread-count',
            namespace: '/api',
          ))['count']
          as int;
  Future<void> markRead(String? id) async => http.request(
    id == null
        ? '/notifications/read-all'
        : '/notifications/${Uri.encodeComponent(id)}/read',
    namespace: '/api',
    method: 'PATCH',
  );
}
