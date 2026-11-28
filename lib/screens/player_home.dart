import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:social_sport_ladder/screens/ladder_config_page.dart';
import 'package:social_sport_ladder/screens/score_base.dart';

import '../Utilities/helper_icon.dart';
import '../Utilities/location.dart';
import '../Utilities/location_button.dart';
import '../Utilities/misc.dart';
import '../Utilities/person_outline_icon.dart';
import '../Utilities/player_image.dart';
import '../constants/constants.dart';
// import '../sports/score_tennis_rg.dart';
import '../help/help_pages.dart';
import '../main.dart';
import '../sports/sport_tennis_rg.dart';
import 'audit_page.dart';
import 'calendar_page.dart';
import 'ladder_selection_page.dart';
import '../Utilities/html_none.dart'
    if (dart.library.html) '../Utilities/html_only.dart';

dynamic playerHomeInstance;
QueryDocumentSnapshot? clickedOnPlayerDoc;
QueryDocumentSnapshot<Object?>? loggedInPlayerDoc;
bool headerSummarySelected = false;
bool showScoresWhenFrozen = true;
int activeUserCourt = -1;

@visibleForTesting
bool shouldShowLocationButton({
  required bool supported,
  required bool isOwnPlayer,
  required bool isPresent,
  required bool isFrozen,
  required bool permissionDenied,
  required IconData checkBoxIcon,
}) {
  return supported &&
      isOwnPlayer &&
      !isPresent &&
      !isFrozen &&
      (checkBoxIcon == Icons.location_off ||
          (permissionDenied && checkBoxIcon == Icons.check_box_outline_blank));
}

Widget headerSummary(
    List<QueryDocumentSnapshot>? players, List<PlayerList> assign) {
  String unAssignedStr = '';
  if (PlayerList.numUnassigned > 0) {
    unAssignedStr = '(${PlayerList.numUnassigned})';
  }
  // print('headerSummary: num: ${PlayerList.numCourts} 4: ${PlayerList.numCourtsOf4} 5: ${PlayerList.numCourtsOf5} 6: ${PlayerList.numCourtsOf6} players:${PlayerList.numPresent}');
  // print('headerSummary: ${PlayerList.numCourts}, ${PlayerList.numCourtsOf4}+${PlayerList.numCourtsOf5}+${PlayerList.numCourtsOf6}');
  return InkWell(
    onTap: () {
      headerSummarySelected = !headerSummarySelected;
      playerHomeInstance!.refresh();
    },
    child: (headerSummarySelected)
        ? Column(
            children: [
              Text(
                  'Present: ${PlayerList.numPresent} out of ${PlayerList.numExpected} expected',
                  style: nameStyle),
              Text(
                  'Courts of 4=${PlayerList.numCourtsOf4}  Courts of 5=${PlayerList.numCourtsOf5}',
                  style: nameStyle),
              if (PlayerList.numCourtsOf6 > 0)
                Text('Courts of 6=${PlayerList.numCourtsOf6}',
                    style: nameStyle),
              (PlayerList.numCourts ==
                      (PlayerList.numCourtsOf4 +
                          PlayerList.numCourtsOf5 +
                          PlayerList.numCourtsOf6))
                  ? Text(
                      'Courts used ${PlayerList.numCourts} of ${PlayerList.totalCourtsAvailable} available',
                      style: nameStyle)
                  : SizedBox(
                      height: 1,
                    ),
              if ((PlayerList.numUnassigned > 0) &&
                  (PlayerList.numCourtsOf5 == PlayerList.numCourts) &&
                  (PlayerList.numCourts == PlayerList.totalCourtsAvailable))
                Text(
                  'Players not on court ${PlayerList.numUnassigned}:marked (Last)\nall available courts are full',
                  style: nameStyle,
                )
              else if (PlayerList.numUnassigned > 0)
                Text(
                  'Players not on court ${PlayerList.numUnassigned}:marked (Last)\nwaiting for more players to check in',
                  style: nameStyle,
                ),
            ],
          )
        : Text(
            '${PlayerList.numPresent}/${PlayerList.numExpected} 4=${PlayerList.numCourtsOf4} 5=${PlayerList.numCourtsOf5} ${(PlayerList.numCourtsOf6 > 0) ? '6=${PlayerList.numCourtsOf6}' : ''} $unAssignedStr',
            style: nameStyle,
          ),
  );
}

class PlayerHome extends StatefulWidget {
  const PlayerHome({super.key});

  @override
  State<PlayerHome> createState() => _PlayerHomeState();
}

class _PlayerHomeState extends State<PlayerHome> {
  List<QueryDocumentSnapshot>? _players;
  int _clickedOnRank = -1;
  int _checkInProgress = -1;
  bool _helperDialogVisible = false;
  // final List<String> _playerCheckinsList = List.empty(growable: true); // saved for later
  late LocationService? _loc;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _targetKey = GlobalKey();

  void refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _fixLocationPermission() async {
    if (_loc == null) {
      return;
    }
    if (!kIsWeb && _loc!.isPermissionDeniedForever) {
      await _loc!.openAppSettingsForPermission();
    } else {
      await _loc!.retryPermissionFlow();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    _loc = LocationService();
    _loc!.init();
    _loc!.addListener(refresh);
    super.initState();
    waitingForFreezeCheckins = false;
  }

  @override
  void dispose() {
    playerHomeInstance = null;
    _loc?.stopTimer();
    _loc?.removeListener(refresh);
    _loc?.dispose();
    _loc = null;

    _scrollController.dispose();
    super.dispose();
  }

  (IconData, String) presentCheckBoxInfo(QueryDocumentSnapshot player) {
    IconData standardIcon = Icons.check_box_outline_blank;
    if (player.get('Present') ?? false) {
      standardIcon = Icons.check_box;
    }
    if (activeUser.admin) return (standardIcon, 'You are on Admin override');

    // this should not happen, as this function should not be called in this circumstance
    if (activeLadderDoc!.get('FreezeCheckIns') ?? false) {
      if (kDebugMode) {
        print(
            'ERROR: checkbox trying to be displayed while the ladder has been frozen');
      }
      return (Icons.cancel_outlined, 'not while the ladder is frozen');
    }
    DateTime? nextPlayDate;
    (nextPlayDate, _) = getNextPlayDateTime(activeLadderDoc!);
    DateTime timeNow = getDateTimeNow();
    if (nextPlayDate == null) {
      return (
        Icons.cancel_outlined,
        'no start time specified for next day of play'
      );
    }

    String nextPlayDateStr = DateFormat('yyyy.MM.dd').format(nextPlayDate);

    List<String> awayList =
        ((player.data() as Map<String, dynamic>?)?['DaysAway'] as String? ?? '')
            .split('|');
    if (!player.get('Present') && awayList.contains(nextPlayDateStr)) {
      return (
        Icons.airplanemode_active,
        '${(player.id == activeUser.id) ?"You":"This player"} gave advance notice in calendar they will not be playing'
      );
    }
    if ((player.data() as Map<String, dynamic>?)?['CantMakeIt'] == true) {
      return (
        Icons.close,
        '${(player.id == activeUser.id) ?"You were ":"This player was "}too late indicating they will not be playing. ${(player.id == activeUser.id) ?"You":"This player"} can play if they clear this in the Calendar'
      );
    }

    // print(' ${dayOfPlay.substring(0, 8)} != ${DateFormat('yyyyMMdd').format(DateTime.now())}');
    if ((timeNow.year != nextPlayDate.year) ||
        (timeNow.month != nextPlayDate.month) ||
        (timeNow.day != nextPlayDate.day)) {
      return (
        Icons.access_time,
        'It is not yet the day of the ladder $nextPlayDateStr'
      );
    }

    // print('comparing ${nextPlayDate.hour + nextPlayDate.minute / 100.0} - ${timeNow.hour + timeNow.minute / 100.0}');
    if (((nextPlayDate.hour + nextPlayDate.minute / 100.0) -
            (timeNow.hour + timeNow.minute / 100.0)) <=
        activeLadderDoc!.get('CheckInStartHours')) {
      if ((!player.get('Present')) && (player.id == activeUser.id)) {
        if (player.get('WaitListRank') > 0 &&
            player.get('WaitListRank') >
                activeLadderDoc!.get('NumberFromWaitList')) {
          return (
            Icons.edit_off,
            'You are on the wait list and not enabled to play this week'
          );
        }
        Position? where;
        int secAgo = 9999;
        if (_loc != null) {
          (where, secAgo) = _loc!.getLast();
        }
        if ((where == null) || (secAgo > 60)) {
          return (Icons.location_off, 'Your location has not been determined');
        }
        if (!_loc!.isLastLocationOk()) {
          return (
            Icons.location_off,
            'You are too far away ${_loc!.getLastDistanceAway().toInt()} m'
          );
        }
      }

      if (player.get('Present')) {
        return (Icons.check_box, 'Checked in and ready to play');
      }
      if (player.id == activeUser.id) {
        if (player.get('WaitListRank') > 0) {
          return (
            Icons.check_box_outline_blank,
            'Ready to check in from wait list if you are going to play'
          );
        } else {
          return (
            Icons.check_box_outline_blank,
            'Ready to check in if you are going to play'
          );
        }
      } else if (activeUser.helper) {
        return (Icons.check_box_outline_blank, 'Helper check in');
      }
    } else {
      if ((player.id == activeUser.id) || (activeUser.helper)) {
        return (
          Icons.access_time,
          'you have to wait until ${activeLadderDoc!.get('CheckInStartHours')} hours before ladder start'
        );
      }
    }

    String loggedInPlayerName = '';
    if (loggedInPlayerDoc != null) {
      loggedInPlayerName = loggedInPlayerDoc!.get('Name');
    } else {
      return (
        Icons.access_time,
        'You are logged in as a Guest:"${activeUser.id}" you can not change the player "${player.get('Name')}"'
      );
    }

    return (
      Icons.access_time,
      'You are logged in as "$loggedInPlayerName"" you can not change the player "${player.get('Name')}"'
    );
  }

  int _getAverageOnCourtOfFive() {
    if ((_players == null) || _players!.isEmpty || (activeLadderDoc == null)) {
      return 0;
    }
    final int totalWeeks =
        ((activeLadderDoc!.get('WeeksPlayed') as num?) ?? 0).toInt();
    double totalFraction = 0.0;
    int countIncludedPlayers = 0;

    for (final player in _players!) {
      final Map<String, dynamic>? playerData =
          player.data() as Map<String, dynamic>?;
      final int onCourtOfFive =
          ((playerData?['OnCourtOfFive'] as num?) ?? 0).toInt();
      final int weeksAway = ((playerData?['WeeksAway'] as num?) ?? 0).toInt();
      final int denominator = totalWeeks - weeksAway;
      if (denominator <= 0) {
        continue;
      }
      totalFraction += onCourtOfFive / denominator;
      countIncludedPlayers++;
    }

    if (countIncludedPlayers == 0) {
      return 0;
    }
    return ((totalFraction / countIncludedPlayers) * 100).toInt();
  }

  Widget unfrozenSubLine(QueryDocumentSnapshot player) {
    _getPlayerImage(player.id);
    clickedOnPlayerDoc = player;
    final Map<String, dynamic>? playerData =
        player.data() as Map<String, dynamic>?;
    final int onCourtOfFive =
        ((playerData?['OnCourtOfFive'] as num?) ?? 0).toInt();
    int weeksPresent =
        activeLadderDoc!.get('WeeksPlayed') - player.get('WeeksAway');
    if (weeksPresent < 1) {
      weeksPresent = 1;
    }
    final int percentCourtOf5 =
        ((onCourtOfFive / weeksPresent) * 100.0).toInt();
    final int averageOnCourtOfFive = _getAverageOnCourtOfFive();
    if (player.id == activeUser.id) {
      if (player.get('Present')) {
        // print('unfrozen stopTimer');
        _loc?.stopTimer();
      }
    }
    IconData checkBoxIcon;
    String presentCheckBoxText;
    (checkBoxIcon, presentCheckBoxText) = presentCheckBoxInfo(player);
    final bool showLocationButton = shouldShowLocationButton(
      supported: locationButtonSupported,
      isOwnPlayer: player.id == activeUser.id,
      isPresent: player.get('Present'),
      isFrozen: activeLadderDoc!.get('FreezeCheckIns') == true,
      permissionDenied: _loc?.isPermissionDenied ?? false,
      checkBoxIcon: checkBoxIcon,
    );
    if (showLocationButton) {
      presentCheckBoxText = 'Press the button to get your location';
    }

    // print('unfrozenSubLine: presentCheckBoxText: $presentCheckBoxText');
    // print('unfrozenSubLine: ${checkBoxIcon == Icons.check_box} || ${(checkBoxIcon == Icons.check_outline_blank)}');
    return Container(
      color: (player.id == activeUser.id)
          ? Colors.green.shade100
          : Colors.blue.shade100,
      child: Padding(
        padding: const EdgeInsets.all(15.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((player.id == activeUser.id) &&
                    (_loc != null) &&
                    ((checkBoxIcon == Icons.check_box) ||
                        (checkBoxIcon == Icons.check_box_outline_blank)))
                  Text(
                      'you are ${_loc!.getLastDistanceAway().toStringAsFixed(1)}m away'),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      height: appFontSize * 1.4 * 2,
                      width: 50,
                      color: (player.id == activeUser.id)
                          ? Colors.green.shade100
                          : Colors.blue.shade100,
                      child: Padding(
                        padding: const EdgeInsets.all(0.0),
                        child: InkWell(
                          onTap: (((player.id == activeUser.id) ||
                                          activeUser.helper) &&
                                      ((checkBoxIcon == Icons.check_box) ||
                                          (checkBoxIcon ==
                                              Icons
                                                  .check_box_outline_blank))) &&
                                  (activeLadderDoc!.get("FreezeCheckIns") !=
                                      true)
                              ? () async {
                                  bool newPresent = false;
                                  if (checkBoxIcon ==
                                      Icons.check_box_outline_blank) {
                                    newPresent = true;
                                  }

                                  writeAudit(
                                      user: activeUser.id,
                                      documentName: player.id,
                                      action: 'Set Present',
                                      newValue: newPresent.toString(),
                                      oldValue:
                                          player.get('Present').toString());
                                  firestore
                                      .collection('Ladder')
                                      .doc(activeLadderId)
                                      .collection('Players')
                                      .doc(player.id)
                                      .update({
                                    'Present': newPresent,
                                    'TimePresent': DateTime.now(),
                                  });
                                }
                              : null,
                          child: (_checkInProgress >= 0)
                              ? const Icon(Icons.refresh,
                                  color: Colors.black, size: 60)
                              : Icon(checkBoxIcon,
                                  size: appFontSize * 1.4 * 2,
                                  color: ((checkBoxIcon == Icons.check_box) ||
                                          (checkBoxIcon ==
                                              Icons.check_box_outline_blank))
                                      ? Colors.black
                                      : Colors.red),
                        ),
                      ),
                    ),
                    if (showLocationButton)
                      _helperDialogVisible
                          ? SizedBox(width: 56, height: appFontSize * 1.4 * 2)
                          : SystemLocationButton(
                              width: 56,
                              height: appFontSize * 1.4 * 2,
                              onPermissionResult: (_) =>
                                  _fixLocationPermission(),
                            ),
                  ],
                ),
                SizedBox(
                  height: 10,
                ),
                InkWell(
                  onTap: (activeUser.admin || (loggedInUser == player.id))
                      ? () async {
                          // print('Select Picture');
                          XFile? pickedFile;
                          try {
                            pickedFile = await ImagePicker()
                                .pickImage(source: ImageSource.gallery);
                          } catch (e) {
                            if (kDebugMode) {
                              print('Exception while picking image $e');
                            }
                          }
                          if (pickedFile == null) {
                            // print('No file picked');
                            return;
                          } else {
                            await uploadPlayerPicture(pickedFile, player.id);
                            if (mounted) {
                              setState(() {
                                if (kDebugMode) {
                                  print(
                                      'picture uploaded for player ${player.id}');
                                }
                              });
                            }

                            // print(pickedFile.path);
                          }
                        }
                      : null,
                  child: (playerImageCache.containsKey(player.id) &&
                          (playerImageCache[player.id] != null) &&
                          enableImages)
                      ? Image.network(
                          playerImageCache[player.id]!,
                          width: 100,
                        )
                      : Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: activeLadderBackgroundColor, width: 5),
                            borderRadius: BorderRadius.circular(15.0),
                            color: Color.lerp(
                                activeLadderBackgroundColor, Colors.white, 0.8),
                          ),
                          width: 100,
                          height: 100,
                          child: Center(
                              child: Text(
                            enableImages
                                ? "Please\nupload\npicture"
                                : 'Images\nhidden',
                            // style: nameStyle,
                          )),
                        ),
                ),
                SizedBox(height: 10),
                (activeUser.helper || (loggedInUser == player.id))
                    ? Container(
                        height: max(appFontSize * 1.4 * 2, appFontSize * 2.7),
                        // width: 50,
                        color: (player.id == activeUser.id)
                            ? Colors.green.shade100
                            : Colors.blue.shade100,
                        child: Padding(
                          padding: const EdgeInsets.all(0.0),
                          child: InkWell(
                              onTap: () {
                                Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (context) => CalendarPage(
                                              typeOfCalendarEvent:
                                                  EventTypes.standard,
                                              fullPlayerList: _players,
                                            )));
                              },
                              child: Row(
                                children: [
                                  Icon(Icons.edit_calendar,
                                      size: appFontSize * 1.4 * 2,
                                      color: Colors.green),
                                  Text(
                                    'Calendar:\nfor Away',
                                    style: nameStyle,
                                  ),
                                ],
                              )),
                        ),
                      )
                    : SizedBox(
                        width: 1,
                      ),
                if ((loggedInUser == player.id) || activeUser.admin)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'No Notice: ${player.get('WeeksAwayWithoutNotice')}',
                            style: errorNameStyle,
                          ),
                          if ((player.get('WeeksAwayWithoutNotice') ?? 0) >= 3)
                            Icon(Icons.warning,
                                color: Colors.yellow, size: appFontSize * 1.2),
                        ],
                      ),
                      Text(
                        'total Away ${player.get('WeeksAway')}\n'
                        'On crt of 5: $percentCourtOf5%\n vs Avg: $averageOnCourtOfFive%\n'
                        'Total weeks: ${activeLadderDoc!.get('WeeksPlayed') - player.get('WeeksAway')}',
                        style: errorNameStyle,
                      ),
                    ],
                  ),
                SizedBox(key: _targetKey, height: 1),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                presentCheckBoxText,
                style: nameStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildPlayerLine(int row, List<PlayerList>? courtAssignments) {
    if (_players == null || row >= _players!.length) {
      return Text(
        'ERROR loading Player for row $row',
        style: nameStyle,
      );
    }

    if ((row == courtAssignments!.length - 1) && (_clickedOnRank >= 0)) {
      final context = _targetKey.currentContext;
      if (context != null) {
        // Ensure the widget is already laid out before trying to scroll
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final RenderObject? widgetRenderObject =
              _targetKey.currentContext?.findRenderObject();
          final RenderObject? scrollRenderObject = _scrollController
              .position.context.storageContext
              .findRenderObject(); // A bit indirect to get the ScrollView's RenderObject

          if (widgetRenderObject != null &&
              scrollRenderObject != null &&
              widgetRenderObject is RenderBox &&
              scrollRenderObject is RenderBox) {
            final RenderBox widgetBox = widgetRenderObject;
            final RenderBox scrollBox = scrollRenderObject;
            final Offset widgetOffsetInScroll = widgetBox.localToGlobal(
              Offset.zero,
              ancestor: scrollBox, // Get the offset relative to the scrollBox
            );
            // Get the visible height of the scroll view
            final double scrollViewHeight = scrollBox.size.height;

            // Get the height of the widget
            final double widgetHeight = widgetBox.size.height;
            final bool isTopVisible = widgetOffsetInScroll.dy >= 0;
            final bool isBottomVisible =
                (widgetOffsetInScroll.dy + widgetHeight) <= scrollViewHeight;

            // print('buildPlayerLine: isTopVisible: $isTopVisible isBottomVisible: $isBottomVisible');
            if (!isTopVisible || !isBottomVisible) {
              Scrollable.ensureVisible(
                context,
                duration: const Duration(milliseconds: 500),
                // Optional: animation duration
                curve: Curves.easeInOut,
                // Optional: animation curve
                alignment:
                    1.0, // Optional: 0.0 for top, 0.5 for center, 1.0 for bottom
              );
            }
          }
        });
      }
    }

    QueryDocumentSnapshot player = _players![row];
    final isUserRow = (player.id == activeUser.id);

    if (row == _checkInProgress) {
      if (player.get('Present')) {
        _checkInProgress = -1;
      }
    }
    PlayerList? plAssignment;
    for (int i = 0; i < courtAssignments.length; i++) {
      if (courtAssignments[i].snapshot.id == player.id) {
        plAssignment = courtAssignments[i];
        break;
      }
    }

    int rank = player.get('Rank');
    // print('buildPlayerLine: $row ${player.id} crt:${plAssignment!.snapshot.id} away: ${plAssignment!.markedAway}');

    Widget icon;
    double iconSize = appFontSize * 1.4;
    if (row == _checkInProgress) {
      icon = Icon(Icons.refresh, color: Colors.green, size: iconSize);
    } else if (player.get('Present')) {
      icon = Icon(Icons.check_box, color: Colors.black, size: iconSize);
    } else if ((plAssignment!.markedAway) ||
        (player.get('WaitListRank') >
            activeLadderDoc!.get('NumberFromWaitList'))) {
      icon = Icon(Icons.horizontal_rule, color: Colors.black, size: iconSize);
    } else {
      icon = PersonOutlineIcon(color: Colors.black, size: iconSize);
    }

    bool isFrozen = false;
    try {
      isFrozen = activeLadderDoc!.get('FreezeCheckIns') as bool? ?? false;
    } catch (e) {
      isFrozen = false;
    }

    int assignedCourt = 0;
    try {
      assignedCourt = numToInt(player.get('AssignedCourt'));
    } catch (e) {
      assignedCourt = 0;
    }

    int weeksRegistered = -1;
    try {
      weeksRegistered = player.get('WeeksRegistered');
    } catch (e) {
      return Text('ERROR: ${player.id} missing WeeksRegistered (Number)');
    }
    int weeksAwayWithoutNotice = -1;
    try {
      weeksAwayWithoutNotice = player.get('WeeksAwayWithoutNotice');
    } catch (e) {
      return Text(
          'ERROR: ${player.id} missing WeeksAwayWithoutNotice (Number)');
    }

    int waitListRank = -1;
    try {
      waitListRank = player.get('WaitListRank');
    } catch (e) {
      return Text('ERROR: ${player.id} missing WaitListRank (Number)');
    }
    final data = player.data() as Map<String, dynamic>?;
    bool cantMakeIt = data != null &&
        data.containsKey('CantMakeIt') &&
        player.get('CantMakeIt');

    // print('buildPlayerLine: _clickedOnRank: $_clickedOnRank vs $row admin: ${activeLadderDoc!.get('Admins').split(",").contains(loggedInUser) } ${player.id} vs $loggedInUser OR $loggedInUserIsSuper');
    return Column(
      children: [
        InkWell(
          onTap: () {
            setState(() {
              if (_clickedOnRank != row) {
                // user just clicked on a new row
                setState(() {
                  if (isUserRow && !player.get('Present')) {
                    _loc?.startTimer();
                  } else if (!isUserRow) {
                    _loc?.stopTimer();
                  }
                  _clickedOnRank = row;
                });
              } else {
                setState(() {
                  _clickedOnRank = -1;
                  clickedOnPlayerDoc = null;
                  _loc?.stopTimer();
                });
              }
            });
          },
          child: Row(mainAxisAlignment: MainAxisAlignment.start, children: [
            if (isFrozen && (assignedCourt > 0))
              SizedBox(
                width: iconSize,
                child: Center(
                  child: Text(
                    'C$assignedCourt',
                    style: TextStyle(
                      fontSize: iconSize * 0.7,
                      fontWeight: FontWeight.bold,
                      // technically the color should be red if the logged in player is on this court
                      // if you want it to match the other display method
                      backgroundColor: (assignedCourt == activeUserCourt)
                          ? Colors.red
                          : courtColors[assignedCourt - 1 % courtColors.length],
                    ),
                  ),
                ),
              )
            else if ((_clickedOnRank == row) ||
                ((assignedCourt == 0) && isFrozen))
              SizedBox(width: iconSize)
            else if (cantMakeIt)
                Icon(Icons.close, color: Colors.red, size: iconSize)
            else icon,
            if (weeksRegistered <= 0)
              Icon(Icons.fiber_new, color: Colors.green, size: iconSize),
            if (weeksAwayWithoutNotice >= 3 && activeUser.helper)
              Icon(Icons.warning, color: Colors.yellow, size: iconSize / 2),

            Expanded(
              child: Text(
                ' $rank${(waitListRank > 0) ? "w$waitListRank" : ""}: ${player.get('Name')}',
                style: isUserRow
                    ? ((player.get('Helper') ?? false)
                        ? italicBoldNameStyle
                        : nameBoldStyle)
                    : ((player.get('Helper') ?? false)
                        ? italicNameStyle
                        : nameStyle),
              ),
            ),
          ]),
        ),
        // if ((_clickedOnRank == row) && ((player.id == loggedInUser) || activeLadderDoc!.get('Admins').split(",").contains(loggedInUser) || player.get('Helper') || loggedInUserIsSuper))
        (_clickedOnRank == row)
            ? unfrozenSubLine(player)
            : SizedBox(
                height: 1,
              ),
      ],
    );
  }

  Future<void> _getPlayerImage(String playerEmail) async {
    if (!enableImages) {
      return;
    }
    if (await getPlayerImage(playerEmail)) {
      // print('_getPlayerImage: doing setState for $playerEmail');
      if (mounted) {
        setState(() {});
      }
    }
  }

  bool waitingForFreezeCheckins = false;

  Color activeLadderBackgroundColor = Colors.brown;
  @override
  Widget build(BuildContext context) {
    playerHomeInstance = this;

    // print('loggedInUserIsAdmin: $_loggedInUserIsAdmin');
    return StreamBuilder<DocumentSnapshot>(
      stream: firestore.collection('Ladder').doc(activeLadderId).snapshots(),
      builder: (BuildContext context,
          AsyncSnapshot<DocumentSnapshot<Object?>> ladderSnapshot) {
        if (ladderSnapshot.error != null) {
          String error =
              'Snapshot error: ${ladderSnapshot.error.toString()} on getting the active ladder $activeLadderId ';
          if (kDebugMode) {
            print(error);
          }
          return Scaffold(
            backgroundColor: Colors.white,
            body: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(error,
                        style: const TextStyle(color: Colors.red)))),
          );
        }
        if (!ladderSnapshot.hasData) {
          // print('ladder_selection_page getting user $loggedInUser but hasData is false');
          return _streamReconnectSpinner();
        }
        if (ladderSnapshot.data == null) {
          // print('ladder_selection_page getting user global ladder but data is null');
          return _streamReconnectSpinner();
        }
        // developer.log('${DateTime.now()} player_home StreamBuilder');
        try {
          activeLadderDoc = ladderSnapshot.data!;

          // this is needed because iphones cache way too much and so do not rebuild
          // the ladder selection page when they are brought up from scratch
          double reqSoftwareVersion =
              (activeLadderDoc!.get('RequiredSoftwareVersion') as num)
                  .toDouble();
          if (reqSoftwareVersion > softwareVersion) {
            changeLoadingMessage('');
            return reloadHtml(context, reqSoftwareVersion);
          }

          activeLadderBackgroundColor =
              stringToColor(activeLadderDoc!.get('Color')) ?? Colors.pink;

          if (activeLadderDoc!.get('FreezeCheckIns')) {
            waitingForFreezeCheckins = false;
            // developer.log('${DateTime.now()} player_home StreamBuilder FROZEN');
            if (showScoresWhenFrozen) {
              return SportTennisRG();
            }
          } else {
            allScoresConfirmed = false;
          }
          activeUserCourt = -1;
          if (!activeLadderDoc!.get("FreezeCheckIns")) {
            showScoresWhenFrozen = true;
          }
          return StreamBuilder<QuerySnapshot>(
              stream: firestore
                  .collection('Ladder')
                  .doc(activeLadderId)
                  .collection('Players')
                  .orderBy('Rank')
                  .snapshots(),
              builder: (BuildContext context,
                  AsyncSnapshot<QuerySnapshot<Object?>> playerSnapshots) {
                try {
                  // print('Ladder snapshot');
                  if (playerSnapshots.error != null) {
                    String error =
                        'Snapshot error: ${playerSnapshots.error.toString()} on getting global ladders ';
                    if (kDebugMode) {
                      print(error);
                    }
                    return Scaffold(
                      backgroundColor: Colors.white,
                      body: SingleChildScrollView(
                          child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Text(error,
                                  style: const TextStyle(color: Colors.red)))),
                    );
                  }
                  // print('in StreamBuilder ladder 0');
                  if (!playerSnapshots.hasData) {
                    // print('ladder_selection_page getting user $loggedInUser but hasData is false');
                    return _streamReconnectSpinner();
                  }
                  if (playerSnapshots.data == null) {
                    // print('ladder_selection_page getting user global ladder but data is null');
                    return _streamReconnectSpinner();
                  }
                  _players = playerSnapshots.data!.docs;

                  // if (activeLadderDoc!.get('FreezeCheckIns')){
                  //   Future.delayed(Duration(milliseconds:500),(){
                  //     if (!context.mounted) return;
                  //     prepareForScoreEntry(activeLadderDoc!, _players);
                  //     showFrozenLadderPage(context, activeLadderDoc!, true);
                  //   });
                  //   return Text('Switching to frozen view');
                  // }
                  loggedInPlayerDoc = null;
                  int numberOfHelpersPresent = 0;
                  int numberOfPlayersPresent = 0;

                  for (var player in _players!) {
                    if (player.id == loggedInUser) {
                      loggedInPlayerDoc = player;
                      activeUser.canBeHelper = loggedInPlayerDoc!.get('Helper');
                    }
                    if (player.get('Present')) {
                      numberOfPlayersPresent++;
                      if (player.get('Helper')) {
                        numberOfHelpersPresent += 1;
                      }
                    }
                  }
                  List<String> nonPlayingHelperStr =
                      activeLadderDoc!.get('NonPlayingHelper').split(',');
                  // print('nonPlayingHelper: $nonPlayingHelperStr activeUser: ${activeUser.id}');
                  if (nonPlayingHelperStr.contains(activeUser.id)) {
                    activeUser.canBeHelper = true;
                    // print('setting canBeHelper to true');
                  }
                  if (!activeUser.canBeHelper) {
                    activeUser.helperEnabled = false;
                  }

                  // if the logged in user is not one of the players, then they are either an admin or a nonPlayingHelper
                  // default admins to admin enabled.
                  if (loggedInPlayerDoc == null) {
                    if (activeUser.canBeAdmin) {
                      activeUser.adminEnabled = true;
                    }
                  }
                  if (!activeUser.canBeAdmin) {
                    activeUser.adminEnabled = false;
                  }
                  DateTime? nextPlayDate;
                  (nextPlayDate, _) = getNextPlayDateTime(activeLadderDoc!);
                  DateTime timeNow = DateTime.now();
                  bool mayFreeze = false;
                  int minToStart = 9999;
                  if (nextPlayDate != null) {
                    minToStart = nextPlayDate.difference(timeNow).inMinutes;
                  }

                  //print('sportsDescriptor:programOnly:${getSportDescriptorString('programOnly')}!');
                  if (getSportDescriptorString('programOnly').isEmpty) {
                    if (numberOfPlayersPresent >= 4) {
                      if (activeUser.admin) mayFreeze = true;
                      if (minToStart < 10) {
                        if (activeUser.helper) {
                          //TODO: can not unfreeze if scores are entered
                          mayFreeze = true;
                        } else if (((minToStart < 5.0) &&
                                (numberOfHelpersPresent == 0)) ||
                            (minToStart <= 0.0)) {
                          // print('mayFreeze: special override, no helpers present, less than 5 minutes to go $nextPlayDate');
                          mayFreeze = true;
                        }
                      }
                    }
                  }
                  // print('mayFreeze: $mayFreeze, nextDate $nextPlayDate, now: ${DateTime.now()}');
                  List<PlayerList>? listOfPlayers =
                      determineMovement(activeLadderDoc!, _players);
                  CourtAssignmentsRgStandard courtAssignments =
                      CourtAssignmentsRgStandard(_players!);

                  for (QueryDocumentSnapshot pl in _players!) {
                    if (pl.id == activeUser.id) {
                      activeUserCourt = 0;
                      try {
                        activeUserCourt = numToInt(pl.get('AssignedCourt'));
                      } catch (e) {
                        activeUserCourt = 0;
                      }
                    }
                  }

                  if (_clickedOnRank <= 0) {
                    _loc?.stopTimer();
                  }
                  return Scaffold(
                    backgroundColor: Color.lerp(
                        activeLadderBackgroundColor, Colors.white, 0.8),
                    appBar: AppBar(
                      title: Text(
                          '${activeLadderDoc!.get('DisplayName') ?? 'No DisplayName attr'}'),
                      backgroundColor: Color.lerp(
                          activeLadderBackgroundColor, Colors.white, 0.3),
                      elevation: 0.0,
                      automaticallyImplyLeading: true,
                      actions: [
                        IconButton.filled(
                            style: IconButton.styleFrom(
                                backgroundColor: Colors.white),
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          HelpPage(page: 'Player')));
                            },
                            icon: Icon(
                              Icons.help,
                              color: Colors.green,
                              size: 30,
                            )),
                        activeUser.admin
                            ? Padding(
                                padding: const EdgeInsets.all(5.0),
                                child: IconButton.filled(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(Icons.supervisor_account,
                                      size: 30),
                                  onPressed: () {
                                    Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (context) =>
                                                const ConfigPage()));
                                  },
                                  enableFeedback: true,
                                  color: Colors.redAccent,
                                  style: IconButton.styleFrom(
                                      backgroundColor: Colors.white),
                                ),
                              )
                            : const SizedBox(width: 2),
                        SizedBox(width: activeUser.admin ? 10 : 1),
                        if (mayFreeze)
                          Padding(
                            padding: const EdgeInsets.all(5.0),
                            child: IconButton.filled(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                waitingForFreezeCheckins
                                    ? Icons.hourglass_bottom
                                    : ((activeLadderDoc!
                                                .get('FreezeCheckIns') ??
                                            false)
                                        ? Icons.pause
                                        : Icons.play_arrow),
                                size: 30,
                              ),
                              onPressed: () async {
                                setState(() {
                                  waitingForFreezeCheckins = true;
                                });
                                developer.log(
                                    '${DateTime.now()} FreezeCheckIns pressed',
                                    name: 'stage1');
                                try {
                                  await prepareForScoreEntry(
                                      activeLadderDoc!, _players);
                                  developer.log(
                                      '${DateTime.now()} FreezeCheckIns pressed',
                                      name: 'after prepareForScoreEntry');
                                } catch (e) {
                                  final String errorText = e
                                      .toString()
                                      .replaceFirst('Exception: ', '');

                                  developer.log(
                                      'Error during prepareForScoreEntry: $errorText',
                                      name: 'error');

                                  // Record known freeze-preparation failures in Audit for phone-only debugging.
                                  if (errorText
                                      .startsWith('Court Assignment Error:')) {
                                    writeAudit(
                                      user: activeUser.id,
                                      documentName: 'LadderConfig',
                                      action: 'Set FreezeCheckIns Failed',
                                      newValue: errorText,
                                      oldValue: (activeLadderDoc
                                                  ?.get('FreezeCheckIns') ??
                                              false)
                                          .toString(),
                                    );
                                  }

                                  if (context.mounted) {
                                    showDialog(
                                      context: context,
                                      builder: (BuildContext ctx) =>
                                          AlertDialog(
                                        title: const Text(
                                            'Unable to Freeze Check-Ins'),
                                        content: Text(errorText),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx),
                                            child: const Text('OK'),
                                          ),
                                        ],
                                      ),
                                    );
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() {
                                      waitingForFreezeCheckins = false;
                                    });
                                  }
                                }
                                // showFrozenLadderPage(context, activeLadderDoc!, true);
                              },
                              enableFeedback: true,
                              color: Colors.green,
                              style: IconButton.styleFrom(
                                  backgroundColor: Colors.white),
                            ),
                          ),
                        const SizedBox(width: 10),
                        // (activeUser.mayGetHelperIcon) ?
                        helperIcon(context, activeLadderId, listOfPlayers,
                            courtAssignments,
                            onDialogVisibilityChanged: (visible) {
                          if (mounted) {
                            setState(() {
                              _helperDialogVisible = visible;
                            });
                          }
                        })
                        // : SizedBox(width: 1),
                        ,
                        SizedBox(width: 20),
                      ],
                    ),
                    body: SingleChildScrollView(
                      key: PageStorageKey('playerScrollView'),
                      controller: _scrollController,
                      scrollDirection: Axis.vertical,
                      child: Column(
                        children: [
                          (urlCache.containsKey(activeLadderId) &&
                                  (urlCache[activeLadderId] != null) &&
                                  enableImages)
                              ? Image.network(
                                  urlCache[activeLadderId]!,
                                  height: 100,
                                )
                              : const SizedBox(
                                  height: 100,
                                ),
                          (listOfPlayers != null)
                              ? headerSummary(_players, listOfPlayers)
                              : Text(
                                  '. . . . . ',
                                  style: nameStyle,
                                ),
                          (listOfPlayers != null)
                              ? ListView.separated(
                                  key: PageStorageKey('playerListView'),
                                  scrollDirection: Axis.vertical,
                                  shrinkWrap: true,
                                  physics: const ScrollPhysics(),
                                  separatorBuilder: (context, index) =>
                                      const Divider(color: Colors.black),
                                  padding: const EdgeInsets.all(8),
                                  itemCount: _players!.length +
                                      1, //for last divider line
                                  itemBuilder: (BuildContext context, int row) {
                                    if (row == _players!.length) {
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                              "END OF PLAYER LIST: $locationStatusString/$lastLocationStatus"
                                              "${androidSdkInt > 0 ? ' [SDK $androidSdkInt, button ${locationButtonSupported ? "on" : "off"}]' : ''}"
                                              "${locationButtonError.isNotEmpty ? ' [button error: $locationButtonError]' : ''}"),
                                          if ((!locationButtonSupported ||
                                                  (_loc?.isPermissionDeniedForever ??
                                                      false)) &&
                                              ((_loc?.isPermissionDenied ??
                                                      false) ||
                                                  (_loc?.isPermissionDeniedForever ??
                                                      false)))
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 8, bottom: 8),
                                              child: ElevatedButton.icon(
                                                onPressed:
                                                    _fixLocationPermission,
                                                icon: Icon(
                                                    ((_loc?.isPermissionDeniedForever ??
                                                                false) &&
                                                            !kIsWeb)
                                                        ? Icons.settings
                                                        : Icons
                                                            .location_searching),
                                                label: Text((_loc
                                                                ?.isPermissionDeniedForever ??
                                                            false) &&
                                                        !kIsWeb
                                                    ? 'Open App Settings for Location'
                                                    : 'Retry Location Permission'),
                                              ),
                                            ),
                                        ],
                                      );
                                    }
                                    return buildPlayerLine(row, listOfPlayers);
                                  },
                                )
                              : Text(
                                  'Administrator Config error: ${PlayerList.errorString}',
                                  style: nameStyle,
                                ),
                        ],
                      ),
                    ),
                  );
                } catch (e, stackTrace) {
                  return Scaffold(
                    backgroundColor: Colors.white,
                    body: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          'player home (players) EXCEPTION: $e\n$stackTrace',
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                  );
                }
              });
        } catch (e, stackTrace) {
          return Scaffold(
            backgroundColor: Colors.white,
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'player home EXCEPTION: $e\n$stackTrace',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ),
          );
        }
      },
    );
  }

  Widget _streamReconnectSpinner() {
    return Scaffold(
      backgroundColor:
          Color.lerp(activeLadderBackgroundColor, Colors.white, 0.8),
      body: const Center(child: CircularProgressIndicator()),
    );
  }
}
