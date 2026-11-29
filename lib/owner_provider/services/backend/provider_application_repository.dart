import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_backend_provider.dart';

class ProviderApplication {
  ProviderApplication._(this.data);
  factory ProviderApplication.parse(Map<String, dynamic> data) {
    if (data['provider_id'] is! String ||
        data['token'] is! String ||
        data['status'] is! String ||
        data['ready'] is! bool ||
        data['checks'] is! Map ||
        data['email_confirmed'] is! bool) {
      throw const FormatException('Invalid application response');
    }
    for (final key in ['email', 'business', 'location', 'services', 'hours']) {
      if ((data['checks'] as Map)[key] is! bool) {
        throw const FormatException('Invalid application checklist');
      }
    }
    for (final key in ['services', 'packages', 'weekly_slots', 'coverage']) {
      if (data[key] is! List || (data[key] as List).any((e) => e is! Map)) {
        throw const FormatException('Invalid application details');
      }
    }
    return ProviderApplication._(Map.unmodifiable(data));
  }
  final Map<String, dynamic> data;
  String get id => data['provider_id'] as String;
  String get token => data['token'] as String;
  String get status => data['status'] as String;
  String get name => data['name'] as String? ?? 'Provider';
  String get email => data['email'] as String? ?? '';
  String get contact => data['contact_number'] as String? ?? '';
  String get area => data['service_area'] as String? ?? '';
  String get origin => data['service_origin_address'] as String? ?? '';
  String? get reason => data['change_reason'] as String?;
  bool get ready => data['ready'] == true;
  bool checked(String key) => (data['checks'] as Map)[key] == true;
  List<Map<String, dynamic>> rows(String key) => (data[key] as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  String get label => switch (status) {
    'pending' => 'Awaiting approval',
    'changes_requested' => 'Changes requested',
    'approved' => 'Approved',
    'suspended' => 'Suspended',
    _ => 'Not approved',
  };
  List<String> get missing => [
    if (!checked('email')) 'Confirm your email',
    if (!checked('business')) 'Complete your name and contact number',
    if (!checked('location')) 'Save your service area and starting address',
    if (!checked('services')) 'Choose services and enable a cleaning package',
    if (!checked('hours')) 'Add working hours that fit a package',
  ];
}

/// Both roles use authenticated RPCs; choosing an Admin screen grants no access.
abstract interface class ProviderApplicationApi {
  Future<ProviderApplication> mine();
  Future<ProviderApplication> detail(String id);
  Future<Map<String, dynamic>> summary();
  Future<Map<String, dynamic>> list(
    String status, {
    Map<String, dynamic>? before,
  });
  Future<ProviderApplication> resubmit(ProviderApplication base);
  Future<ProviderApplication> review(
    ProviderApplication base, {
    required bool approve,
    Set<String> checks = const {},
    String? reason,
  });
}

class ProviderApplicationRepository implements ProviderApplicationApi {
  ProviderApplicationRepository(this.backend);
  final SupabaseBackendProvider backend;
  SupabaseClient get _client => backend.client;
  Future<T> _read<T>(Future<T> Function() action) async {
    final actor = _client.auth.currentUser?.id;
    if (actor == null) throw StateError('Sign in again');
    final result = await action();
    if (_client.auth.currentUser?.id != actor) {
      throw StateError('Session changed');
    }
    return result;
  }

  @override
  Future<ProviderApplication> mine() => _read(
    () async => ProviderApplication.parse(
      Map<String, dynamic>.from(
        await _client.rpc('my_provider_application') as Map,
      ),
    ),
  );
  @override
  Future<ProviderApplication> detail(String id) => _read(() async {
    final value = ProviderApplication.parse(
      Map<String, dynamic>.from(
        await _client.rpc(
              'admin_provider_application',
              params: {'p_provider_id': id},
            )
            as Map,
      ),
    );
    if (value.id != id) {
      throw const FormatException('Application identity changed');
    }
    return value;
  });
  @override
  Future<Map<String, dynamic>> summary() => _read(
    () async => Map<String, dynamic>.from(
      await _client.rpc('admin_provider_application_summary') as Map,
    ),
  );
  @override
  Future<Map<String, dynamic>> list(
    String status, {
    Map<String, dynamic>? before,
  }) => _read(
    () async => Map<String, dynamic>.from(
      await _client.rpc(
            'admin_provider_applications',
            params: {
              'p_status': status,
              'p_before_at': before?['submitted_at'],
              'p_before_id': before?['provider_id'],
            },
          )
          as Map,
    ),
  );
  @override
  Future<ProviderApplication> resubmit(ProviderApplication base) => _read(
    () async => backend.snapshots.write(
      () async => ProviderApplication.parse(
        Map<String, dynamic>.from(
          await _client.rpc(
                'resubmit_provider_application',
                params: {'p_expected_token': base.token},
              )
              as Map,
        ),
      ),
    ),
  );
  @override
  Future<ProviderApplication> review(
    ProviderApplication base, {
    required bool approve,
    Set<String> checks = const {},
    String? reason,
  }) => _read(
    () async => backend.snapshots.write(
      () async => ProviderApplication.parse(
        Map<String, dynamic>.from(
          await _client.rpc(
                'review_provider_application',
                params: {
                  'p_provider_id': base.id,
                  'p_expected_token': base.token,
                  'p_action': approve ? 'approve' : 'request_changes',
                  'p_checklist': checks.toList(),
                  'p_reason': reason?.trim(),
                },
              )
              as Map,
        ),
      ),
    ),
  );
}
