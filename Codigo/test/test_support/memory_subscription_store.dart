import 'package:mixgo/services/subscription_service.dart';

class MemorySubscriptionStore implements SubscriptionStore {
  final Map<int, SubscriptionPlan> plans = {};

  @override
  Future<SubscriptionPlan?> readPlan(int userId) async => plans[userId];

  @override
  Future<void> writePlan(int userId, SubscriptionPlan plan) async {
    plans[userId] = plan;
  }
}
