import 'package:feedtech/core/utils/validators.dart';
import 'package:feedtech/features/requests/domain/buy_request.dart';

/// Publishes a buyer request. Returns its id and how many sellers offer that product.
class PublishRequest {
  const PublishRequest(this.requests);
  final RequestRepository requests;
  Future<(String, int)> call(RequestInput input) async {
    check(input.problem());
    final id = await requests.publish(input);
    final sellers = await requests.sellersOf(input.materialId).catchError((Object _) => 0);
    return (id, sellers);
  }
}
