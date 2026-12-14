import 'package:flutter_test/flutter_test.dart';
import 'package:pwrlens/data/customer_source.dart';
import 'package:pwrlens/data/repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DemoCustomerSource source;

  setUp(() async {
    final repo = CustomerRepository();
    await repo.loadDemo();
    source = DemoCustomerSource(repo, stepDelay: Duration.zero);
  });

  test('finds the demo customer and reports progress', () async {
    final messages = <String>[];
    final rec = await source.fetchByEmail('JohnDoe@gmail.com', onProgress: messages.add);
    expect(rec.customer.fullName, 'John Doe');
    expect(messages, isNotEmpty);
  });

  test('throws CustomerNotFound for an unknown email', () async {
    expect(
      () => source.fetchByEmail('nobody@example.com'),
      throwsA(isA<CustomerNotFound>()),
    );
  });
}
