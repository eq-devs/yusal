import 'package:yusal/features/voice/model/guide.dart';

const _side = 'side of the room by the compass; it has to have a wall there';
const _floor = 'the floor; the one being edited when left out';
const _undo = 'It can be undone.';

const guides = <String, Guide>{
  'nav.tab': Guide(
      "Opens one of the app's three main pages and closes whatever is over it. Use it when the user wants to go somewhere else in the app. Not for views of the open house: that is editor.view. Returns only that it was opened.",
      params: {
        'tab':
            "houses is the user's own houses, explore is other people's, me is the account"
      }),
  'nav.open': Guide(
      "Opens a thing listed on the screen, such as another person's house. Use it only for what the list on the screen names. Not for the user's own houses: that is houses.open. Returns the name of what was opened.",
      params: {
        'kind': 'what sort of thing it is',
        'ref': 'its short name on the screen'
      }),
  'houses.create': Guide(
      'Makes a new house from a template or an empty outline and opens it. Use it when the user wants a new house and has not described its rooms. When they give floors and bedrooms use design.plan_house. The house that was open is kept.',
      params: {
        'template':
            'blank is an empty outline, kz the Kazakh house, three and five are by number of rooms, two has two floors; blank when left out',
        'name': 'name of the new house; the app gives one when left out',
        'width_mm': 'west to east, millimetres, 4000 to 30000',
        'depth_mm': 'south to north, millimetres, 4000 to 30000'
      }),
  'houses.open': Guide(
      "Opens one of the user's own houses by its name. Use it when they name a house to go to. When several names fit it fails and lists them; ask which. Returns nothing but that it was opened.",
      params: {'name': "the house's name or a clear part of it, as the user said it"}),
  'design.create_house': Guide(
      'Builds a whole house from a specification you write and puts it in place of the open one. Use it only for a house design.plan_house cannot describe: more than 2 floors, or rooms wanted in particular places. For anything else use design.plan_house. Returns the rooms that were built, "issues" the checks found and "not_built" for what did not fit.',
      params: {'spec': 'the house: outline, floors, rooms, doors and windows, in millimetres from the south-west corner'}),
  'design.plan_house': Guide(
      'Lays out a whole house from what it must have and puts it in place of the open one. Use it once the size, floors and bedrooms are known. Not for changing a house that is there. Returns "plan" and "plans", how many layouts were found, and the rooms; "too_small" means the rooms do not fit. It can be undone.',
      params: {
        'width_mm':
            'west to east, millimetres, 4000 to 30000; give it with depth_mm, or give area_sqm',
        'depth_mm': 'south to north, millimetres, 4000 to 30000',
        'area_sqm':
            'total floor area in square metres, when the user gave an area and no sides',
        'floors': '1 or 2; 1 when left out',
        'bedrooms': 'number of bedrooms, 1 to 8',
        'bathrooms': '1 or 2; 1 when left out',
        'entrance': 'compass side the main door faces; any side when left out',
        'hall': 'an entrance hall; there when left out, false when the user wants none',
        'boiler': 'a boiler room; there when left out, false when the user wants none',
        'storage': 'a storage room; only when the user spoke of it',
        'dining': 'a separate dining room; only when the user spoke of it',
        'plan': 'which of the layouts found, from 1; the best when left out',
        'name': 'name of the house'
      },
      example: {
        'width_mm': 12000,
        'depth_mm': 10000,
        'floors': 1,
        'bedrooms': 3
      }),
  'design.add_room': Guide(
      'Cuts a new rectangular room out of the floor being edited. Use it when the user wants one more room of a given size. Not for dividing a room in two: that is design.split_room. Rooms under it get smaller, and it is refused when a wall would come closer than 300 mm to another. Returns the new room.',
      params: {
        'type': 'what the room is used for; custom with a name for any other use',
        'name': 'its name, when the user gave one',
        'where':
            'corner, middle of a side, or centre of the house; or give x_mm and y_mm',
        'x_mm': 'its west edge, millimetres from the west wall of the house',
        'y_mm': 'its south edge, millimetres from the south wall of the house',
        'w_mm': 'west to east, millimetres, at least 300',
        'd_mm': 'south to north, millimetres, at least 300'
      },
      example: {
        'type': 'bedroom',
        'where': 'southwest',
        'w_mm': 3000,
        'd_mm': 4000
      }),
  'design.split_room': Guide(
      'Divides one room into two with a new wall. Use it when the user wants a room divided. Not for a new room of a given size: that is design.add_room. The part that keeps the name is the old room; the other part is new and is returned.',
      params: {
        'room': 'the room to divide',
        'wall':
            'which way the new wall runs: north_south gives a west and an east part, east_west a south and a north part',
        'at_mm':
            "millimetres from the room's west edge (north_south) or south edge (east_west); the middle when left out"
      }),
  'design.add_floor': Guide(
      'Adds an empty floor above a floor. Use it for "another floor" when nothing is said of its rooms. For one with the same rooms use design.copy_floor. A house has at most 6 floors. Returns the new floor.',
      params: {'floor': 'the floor to add it above; $_floor'}),
  'design.copy_floor': Guide(
      'Adds a floor above with the same rooms, doors and windows. Use it when the user wants the next floor just like this one. For an empty floor use design.add_floor. A house has at most 6 floors. Returns the new floor.',
      params: {'floor': 'the floor to copy; $_floor'}),
  'design.add_stair': Guide(
      'Puts a staircase on a floor, up to the one above. Use it when a house of several floors has none there. It needs free space, and a floor above to lead to. Returns the new stair.',
      params: {
        'floor': _floor,
        'x_mm':
            'its west edge, millimetres from the west wall of the house; a free place when left out',
        'y_mm': 'its south edge, millimetres from the south wall of the house',
        'w_mm': 'west to east, millimetres',
        'd_mm': 'south to north, millimetres',
        'type': 'straight, L with one turn, or U with two; it fits the space when left out'
      }),
  'design.move_stair': Guide(
      'Moves a staircase to another place on its floor. Use it when the user names a new place for it. For its shape or direction use design.set_stair. $_undo Returns the stair.',
      params: {
        'stair': 'the stair; may be left out when the floor has one',
        'x_mm': 'its new west edge, millimetres from the west wall of the house',
        'y_mm': 'its new south edge, millimetres from the south wall of the house',
        'w_mm': 'new size west to east, millimetres; as it was when left out',
        'd_mm': 'new size south to north, millimetres; as it was when left out'
      }),
  'design.set_stair': Guide(
      'Changes the shape of a staircase, where it starts or which way it turns. Use it for "make it L-shaped" or "start from the other side". For its place use design.move_stair. What is left out stays as it is. Returns the stair.',
      params: {
        'stair': 'the stair; may be left out when the floor has one',
        'type': 'straight, L with one turn, or U with two',
        'start': 'the edge of its box on the plan where the first step is',
        'turn': 'which way it turns going up; not for a straight one'
      }),
  'design.delete_stair': Guide(
      'Removes a staircase. Use it only when the user asks for that. When the floor has several and it is not clear which, ask. $_undo',
      params: {'stair': 'the stair; may be left out when the floor has one'}),
  'design.set_floor_height': Guide(
      'Sets how high a floor is, from its floor to the next. Use it for the height of the storey or the ceiling. Not for the height of a window: that is design.set_opening_height. It changes the walls and the cost. $_undo',
      params: {'floor': _floor, 'height_mm': 'millimetres, 2400 to 6000'},
      example: {'height_mm': 3000}),
  'design.set_size': Guide(
      'Sets the outer size of the whole house. Use it when the user gives the size of the house. Not for one room: that is design.resize_room. The outer walls move and the rooms at them grow or shrink. A side that is left out stays.',
      params: {
        'width_mm': 'west to east, millimetres, 4000 to 30000',
        'depth_mm': 'south to north, millimetres, 4000 to 30000'
      },
      example: {'width_mm': 12000, 'depth_mm': 10000}),
  'design.mirror': Guide(
      'Flips the whole house as in a mirror, all floors with their furniture. Use it when the user wants the house the other way round. Not for swapping two rooms: that is design.swap_rooms. $_undo',
      params: {
        'direction':
            'left_right swaps west and east, top_bottom swaps north and south'
      }),
  'design.rename_room': Guide(
      'Gives a room another name. Use it for any name the user says. It changes no walls and not what the room is used for: that is design.set_room_type. Returns the room.',
      params: {
        'room': 'the room',
        'name': 'the name as the user said it, in the basic form of the word'
      }),
  'design.set_room_type': Guide(
      'Changes what a room is used for, which decides its colour, its checks and its furniture. Use it for "make this a bedroom". For a use that is not in the list, such as a study, use design.rename_room. A room that has an automatic name gets the one of its new use.',
      params: {'room': 'the room', 'type': 'the new use'}),
  'design.merge_rooms': Guide(
      'Takes out the wall between two rooms that touch and makes them one. Use it for "join the kitchen and the living room". The first keeps its name and use, and doors in that wall go. Rooms that do not touch are refused. $_undo',
      params: {'a': 'the room that stays', 'b': 'the room that joins it'}),
  'design.add_opening': Guide(
      "Puts one door or window in the middle of the free part of a room's wall, at the usual size. Use it once for each one wanted. For its size call design.resize_opening afterwards with the name returned. It fails when there is no room on that wall. Returns the new opening.",
      params: {
        'room': 'the room',
        'side': _side,
        'kind': 'door, window, or sliding for a sliding door'
      },
      example: {'room': 'r1', 'side': 'north', 'kind': 'window'}),
  'design.delete_opening': Guide(
      'Removes one door or window. Use it only when it is clear which one; when several fit, ask. Not for making it smaller. $_undo',
      params: {'opening': 'the door or window'}),
  'design.resize_opening': Guide(
      'Sets the width of a door or window. It stays at its place on the wall. For its height or how high it sits above the floor use design.set_opening_height. It is refused when the wall has no space for it.',
      params: {
        'opening': 'the door or window',
        'width_mm':
            'the new width itself, not a change, in millimetres, 200 to 12000'
      },
      example: {'opening': 'o1', 'width_mm': 1500}),
  'design.flip_door': Guide(
      'Makes a door open the other way. Use it when the door is hung on the wrong side or opens into the wrong room. It then opens into the room on the other side; its hinges stay. Not for windows.',
      params: {'opening': 'the door'}),
  'design.set_main_entrance': Guide(
      'Marks a door in an outer wall as the main entrance. Use it when the user says which door is the front door. It moves no door: for that use design.move_opening. An inner door is refused.',
      params: {'opening': 'a door in an outer wall'}),
  'design.set_roof': Guide(
      'Sets the shape of the roof. Use it for flat, two-sided or four-sided roofs. Its covering is a material and not set here. Changes the cost. $_undo',
      params: {
        'type': 'flat, gable with two slopes, or hip with four slopes'
      }),
  'design.add_furniture': Guide(
      'Puts one piece of furniture in a free place in a room. Use it once for each piece. For a particular place move it afterwards with design.move_furniture. It fails when there is no space. Returns the new piece.',
      params: {'room': 'the room', 'kind': 'what to put there'}),
  'design.delete_furniture': Guide(
      'Removes one piece of furniture. Use it once for each piece. Only when it is clear which one; when several fit, ask. $_undo',
      params: {'furniture': 'the piece'}),
  'design.resize_room': Guide(
      'Moves one wall of a room so that the room gets bigger or smaller. Use it for "wider", "a metre longer", "to four metres". The whole wall line moves, so the rooms beyond it change by as much and are returned too. An outer wall does not move: design.set_size changes the house. Give size_mm or by_mm, never both.',
      params: {
        'room': 'the room',
        'side': 'the wall that moves; the opposite one stays',
        'size_mm':
            "the room's new size across that wall, millimetres",
        'by_mm':
            'how much bigger it gets across that wall, millimetres; negative for smaller'
      },
      example: {'room': 'r1', 'side': 'east', 'by_mm': 500}),
  'design.swap_rooms': Guide(
      'Exchanges the use and the name of two rooms. Use it for "the kitchen where the bedroom is". Walls, doors, windows and sizes stay. $_undo',
      params: {'a': 'one room', 'b': 'the other room'}),
  'design.move_opening': Guide(
      'Slides a door or window along its wall, or puts it in the middle of another wall. Use toward with by_mm for a distance, or room with side for another wall. It has to stay whole on one wall. $_undo',
      params: {
        'opening': 'the door or window',
        'shift_mm':
            'the older way: millimetres to the north or east, negative for south or west',
        'toward': 'direction to slide, along its wall',
        'by_mm': 'how far, millimetres',
        'room': 'with side: the room whose wall it goes to',
        'side': 'with room: $_side'
      },
      example: {'opening': 'o1', 'toward': 'east', 'by_mm': 500}),
  'design.move_furniture': Guide(
      'Moves a piece of furniture by a distance, turns it a quarter, or both. Use toward with by_mm. To put it in another room, delete it and add it there. $_undo',
      params: {
        'furniture': 'the piece',
        'east_mm': 'the older way: millimetres to the east, negative for west',
        'north_mm':
            'the older way: millimetres to the north, negative for south',
        'toward': 'direction to move',
        'by_mm': 'how far, millimetres',
        'turn': 'true for a quarter turn where it stands'
      },
      example: {'furniture': 'u1', 'toward': 'north', 'by_mm': 1000}),
  'editor.select': Guide(
      'Selects one thing on the plan and shows it. Use it when the user asks where something is or which one you mean. It changes nothing in the house. Give one of the three.',
      params: {
        'room': 'a room',
        'opening': 'a door or window',
        'furniture': 'a piece of furniture'
      }),
  'editor.show_floor': Guide(
      "Shows another floor on the plan. Use it before working on rooms of a floor that is not open: only the open floor's things have names. It changes nothing in the house. The next screen lists what is on that floor.",
      params: {'floor': 'the floor to show'}),
  'editor.undo': Guide(
      'Takes back the last change of the design. All that one sentence changed is one step. Use it for "undo", and before doing something else instead of what you just did. Returns how many steps were taken back.',
      params: {'steps': 'how many changes, 1 to 20; 1 when left out'}),
  'editor.redo': Guide(
      'Brings back what was undone. Use it right after an undo the user regrets. After a new change there is nothing to bring back. Returns how many steps came back.',
      params: {'steps': 'how many changes, 1 to 20; 1 when left out'}),
  'design.delete_room': Guide(
      'Removes a room with its walls, doors and windows; its space goes to a neighbour or outside the house. Use it only when it is clear which room; when several fit, ask. To make two rooms one use design.merge_rooms. The app shows the user what goes and asks before it runs.',
      params: {'room': 'the room'}),
  'design.set_opening_height': Guide(
      'Sets how tall a door or window is, how high it starts above the floor, or both. Use it for "lower the sill" or "to the ceiling". For its width use design.resize_opening. What is left out stays; it has to end under the ceiling.',
      params: {
        'opening': 'the door or window',
        'height_mm':
            'height of the opening itself, millimetres, 200 to 6000',
        'sill_mm': 'from the floor to its lower edge, millimetres, 0 to 3000'
      },
      example: {'opening': 'o1', 'sill_mm': 900}),
  'design.set_wall_thickness': Guide(
      'Sets how thick the wall on one side of a room is. Use it only when the user gives a thickness. It moves no wall: for that use design.resize_room. It changes the clear area and the cost.',
      params: {
        'room': 'the room',
        'side': _side,
        'thickness_mm': 'millimetres, 80 to 800'
      }),
  'form.fill': Guide(
      'Writes values into the inputs of the page that is open. Use it when the page lists fields. All values are written or none. It sends nothing.',
      params: {'values': 'field name to value, only for fields the screen lists'}),
  'form.submit': Guide(
      'Sends what the page has filled in, as its main button does. Use it only when the user says to send. The app asks the user before it goes out. When they decline, do not repeat it.'),
  'design.command': Guide(
      'Runs any command of the design engine by name. Use it only for what no other tool does, such as sockets, balconies, chimneys, fences, notes. Prices, payments and money spent are refused: the user writes them. Read how the command is written with design.command_help first when it is offered. Returns what was created; "bad_command_arguments" comes with the right form of the arguments.',
      params: {
        'kind': 'the command',
        'arguments':
            "the command's own arguments; lengths in millimetres, and names from the screen where an id is wanted"
      },
      example: {
        'kind': 'AddUtility',
        'arguments': {'floorId': 'f1', 'kind': 'socket', 'x': 500, 'y': 500}
      }),
  'design.describe': Guide(
      'Reads the house in full: axes, rooms, openings and furniture with ids. Use it only when the scene does not say what you need, since the answer is long. For the problems of a plan use design.problems when offered. It changes nothing.',
      params: {
        'floor': _floor,
        'checks': 'true to add what the layout rules find',
        'cost': 'true to add the estimate',
        'kinds': 'true to add the kinds of rooms, furniture and points there are'
      }),
  'design.measure_room': Guide(
      'Measures a room between its finished walls. Use it when the user asks how big a room is or whether something fits. The area in the scene is larger, as it includes half the walls. Returns the clear area in square metres and the narrowest clear width in millimetres.',
      params: {'room': 'the room'}),
  'design.locate_shared_wall': Guide(
      'Finds the wall between two rooms, selects it and measures it. Use it when the user speaks of that wall. It moves nothing. Returns where it runs and its length, or says that the rooms do not touch.',
      params: {'a': 'one room', 'b': 'the other room'}),
  'cost.show': Guide(
      'Opens the cost of the house, or of one part of it, and returns what the estimate says. Use it for every question about money: amounts come only from here. Amounts are in the currency returned. "labour" is work and "materials_to_buy" goods; "share_percent" is the part of the whole house.',
      params: {
        'part': 'the part of the house; the whole house when left out'
      }),
  'cost.savings': Guide(
      'Shows where the house could be built for less, the biggest saving first. Use it for "how can I save". It changes nothing. Each idea says what it saves, what speaks against it and the command that would do it: tell the user the caution too.'),
  'cost.funds': Guide(
      'Shows how far an amount of money builds the house, stage by stage. Use it when the user says how much they have. It saves nothing. Returns the last stage that is paid in full and what the next one is short of.',
      params: {
        'funds':
            'the money in the currency of the estimate, as a whole number: ten million is 10000000'
      },
      example: {'funds': 10000000}),
  'editor.view': Guide(
      'Switches how the house is shown. Use it for "show it from outside" or "walk me through". It changes nothing in the house. To point at one thing on the plan use editor.select.',
      params: {
        'view':
            'plan is the drawing, exterior the house from outside, walk from inside, budget the cost',
        'room': 'with walk: the room to stand in'
      }),
  'design.preview_wall_move': Guide(
      'Tries moving the wall between two rooms and measures both, without changing the plan. Use it when the user wants to see first, or sets a condition such as a least area. Give distance_mm or target_area_sqm, not both. Tell the user both areas and wait for their decision. Returns preview_id.',
      params: {
        'grow': 'the room that gains space',
        'shrink': 'the room that gives it up',
        'distance_mm': 'how far the wall moves, millimetres',
        'target_area_sqm': 'wanted clear area of the growing room, square metres',
        'min_remaining_sqm':
            'least clear area the other room must keep, square metres'
      }),
  'design.finish_wall_preview': Guide(
      'Applies or drops the wall move that was tried. Use it only after the user has decided, in a later sentence. A preview the plan has moved on from is refused: try it again. $_undo',
      params: {
        'preview_id': 'the pending preview on the screen',
        'decision': 'apply to change the plan, cancel to leave it'
      }),
  'design.command_help': Guide(
      'Returns how a command of the design engine is written: each argument, its type and which are needed. Call it before the first design.command of a kind you have not used in this conversation. It changes nothing. Do not tell the user about it.',
      params: {'kind': 'the command to read about'}),
  'design.problems': Guide(
      'Checks the plan against the layout rules and lists what is wrong: rooms without a door, no window, too narrow. Use it for "is something wrong" or "what is missing". It changes nothing. Each problem names its things; explain the worst in plain words and offer to fix one.'),
  'cost.options': Guide(
      'Lists the materials that can be chosen for the walls, the facade and the roof, and what each would change the whole budget by. Use it for "how much more would brick be" and before cost.choose. It changes nothing. Tell the user the cautions of the one they ask about.',
      params: {'part': 'the part of the house; all when left out'}),
  'cost.choose': Guide(
      'Builds the walls, the facade or the roof from another material. Use it only when the user has said which one. When they only ask what it would cost use cost.options. Returns the budget before and after. $_undo',
      params: {
        'of':
            'outerUnit is what outside walls are laid from, innerUnit inside walls, facade the finish outside, roof the covering',
        'material': 'a "material" of cost.options for the same "of"'
      }),
  'cost.pick_region': Guide(
      'Opens the list of regions whose prices the estimate can use; the user taps one. Use it when they want the prices of their city or region. It changes nothing until they pick. Do not say that the prices have changed.'),
  'share.builder': Guide(
      'Opens the page with the link a builder can price the house from. Use it when the user wants a builder to see the house or give a price. Nothing is sent: the user sends it there. Do not say that it was sent.'),
  'share.export': Guide(
      'Opens the export of the estimate as a table for Excel. Use it when the user wants the estimate as a file. The user picks who it is for and where it goes. Do not say that it was sent or saved.'),
};
