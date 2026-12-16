import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/walk.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/walk_detail_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_walks.dart';

void main() {
  late FakeWalkApi api;
  late AuthViewModel auth;
  late WalkDetailViewModel model;

  setUp(() {
    api = FakeWalkApi(
      people: const [
        Attendee(name: 'Mary', status: RsvpStatus.going, organiser: true),
      ],
    );
    auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(testSession()),
    );
    model = WalkDetailViewModel(api: api, auth: auth, walkId: 1);
  });

  test('a guest sees the walk but not who is coming', () async {
    await model.load();

    expect(api.calls, ['walk guest']);
    expect(model.walk!.title, 'Sunday loop');
    expect(model.walk!.meetingPoint, isNull);
    expect(model.attendees, isNull);
  });

  test('going shows who is coming, being interested hides it', () async {
    await auth.restore();
    await model.load();
    expect(api.calls, isNot(contains('attendees')));

    expect(await model.respond(RsvpStatus.going), isNull);
    expect(model.walk!.myRsvp, RsvpStatus.going);
    expect(model.attendees!.single.name, 'Mary');

    expect(await model.respond(RsvpStatus.interested), isNull);
    expect(model.walk!.myRsvp, RsvpStatus.interested);
    expect(model.attendees, isNull);
  });

  test('leaving takes the answer back', () async {
    api.detail = {'myRsvp': 'GOING'};
    await auth.restore();
    await model.load();
    expect(model.attendees, isNotNull);

    expect(await model.leave(), isNull);
    expect(model.walk!.myRsvp, isNull);
    expect(model.attendees, isNull);
  });

  test('a walk that filled up meanwhile says so and is refreshed', () async {
    await auth.restore();
    await model.load();
    api.refusal = const ApiException('This walk is full', statusCode: 409);
    api.detail = {'placesLeft': 0};

    expect(await model.respond(RsvpStatus.going), 'This walk is full');
    await pumpEventQueue();

    expect(model.walk!.isFull, isTrue);
    expect(model.walk!.myRsvp, isNull);
    expect(model.busy, isFalse);
  });

  test('the organiser can cancel and everyone stays listed', () async {
    api.detail = {'organisedByMe': true, 'myRsvp': 'GOING'};
    await auth.restore();
    await model.load();

    expect(await model.cancel(), isNull);
    expect(model.walk!.status, WalkStatus.cancelled);
    expect(model.attendees, isNotNull);
  });

  test('an expired login when answering shows the walk as a guest', () async {
    await auth.restore();
    await model.load();
    api.refusal = const ApiException('expired', statusCode: 401);

    expect(await model.respond(RsvpStatus.going), 'expired');
    await pumpEventQueue();

    expect(auth.isLoggedIn, isFalse);
    expect(api.calls.last, 'walk guest');
    expect(model.walk!.meetingPoint, isNull);
    expect(model.busy, isFalse);
  });

  test(
    'after logging out nothing private stays if the walk cannot be loaded',
    () async {
      api.detail = {'myRsvp': 'GOING'};
      await auth.restore();
      await model.load();
      expect(model.attendees, isNotNull);

      api.error = const ApiException('expired', statusCode: 401);
      await model.load();

      expect(auth.isLoggedIn, isFalse);
      expect(model.walk, isNull);
      expect(model.attendees, isNull);
      expect(model.error, isNotNull);
    },
  );

  test('an answer whose reply was lost shows once the walk reloads', () async {
    await auth.restore();
    await model.load();
    api.refusal = const ApiException('unreachable');
    api.detail = {'myRsvp': 'GOING'};

    expect(await model.respond(RsvpStatus.going), 'unreachable');
    await pumpEventQueue();

    expect(model.walk!.myRsvp, RsvpStatus.going);
  });

  test('who is coming is loading until it arrives or fails', () async {
    api.detail = {'myRsvp': 'GOING'};
    await auth.restore();
    final hold = api.holdPeople = Completer<void>();
    final load = model.load();
    await pumpEventQueue();
    expect(model.attendees, isNull);
    expect(model.attendeesFailed, isFalse);

    api.peopleError = const ApiException('unreachable');
    hold.complete();
    await load;
    expect(model.attendeesFailed, isTrue);

    api.peopleError = null;
    await model.load();
    expect(model.attendees, isNotNull);
    expect(model.attendeesFailed, isFalse);
  });

  test('logging in loads the walk again with the meeting point', () async {
    await model.load();
    expect(model.seenAsGuest, isTrue);
    await auth.login(email: 'hiker@example.com', password: 'correct horse');
    await pumpEventQueue();

    expect(api.calls, ['walk guest', 'walk signed-token']);
    expect(model.seenAsGuest, isFalse);
    expect(model.walk!.meetingPoint, 'Trailhead car park');
  });

  test('a load started before an answer does not undo it', () async {
    await auth.restore();
    final hold = api.hold = Completer<void>();
    final load = model.load();
    api.hold = null;

    await model.respond(RsvpStatus.going);
    hold.complete();
    await load;

    expect(model.walk!.myRsvp, RsvpStatus.going);
  });

  test('a failed refresh says so and keeps the walk on show', () async {
    await model.load();
    api.error = const ApiException('unreachable');
    await model.load();

    expect(model.error, contains('need an internet connection'));
    expect(model.walk, isNotNull);
    expect(model.notFound, isFalse);
  });

  test('an unknown walk cannot be retried', () async {
    api.error = const ApiException('Walk 1 not found', statusCode: 404);
    await model.load();

    expect(model.notFound, isTrue);
    expect(model.error, 'This walk is no longer available.');
  });
}
