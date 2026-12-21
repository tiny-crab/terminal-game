1. The game interface is a computer terminal.
2. The player is learning how to use the terminal.
3. The fake OS is something for the user to explore via the terminal commands.
4. Players can "port" into other systems, the first one being a simple page filled with bytes, but it's corrupted. Players can start to run a program that works on one byte at a time in that file, and dumps it into a file once uncorrupted in the player's home system.
5. Some bytes will just be alphanumeric characters. Consider these "items" that the player can use in certain circumstances.

Commands the player can use on the home system:
* list (list files in the home system)
* open (display a file)
* port (port to another system)

imagine the following as an example of the player first opening and interacting with the game

```
> start

'start' command not recognized. Valid commands: list, open, port

> open

'open' command missing argument. Valid structure: open <file_name>

> port

'port' command missing argument. Valid structure: port <external_system>

> list

collec.byt
systems.prt
cmds
whoami

> open cmds

-----------------------------------------------
|                                             |
| list                                        |
|    shows files in system                    |
| open <file_name>                            |
|    opens a file                             |
| port <external_system>                      |
|    ports to a system defined in a .prt file |
|                                             |
-----------------------------------------------


> open collec.byt

File is empty.

> open whoami

Locked. Key?
> password123
Construct key from what file?
1 - collec.byt
Error - byt file does not contain characters needed to construct key.

> open systems.prt

---------------------------------------
|                                     |
| centauri                            |
|    445-6.ft                         |
|    lo: 2144-12-04                   |
|    ca: 2139-03-15                   |
|                                     |
---------------------------------------

> port centauri

...
Connecting...
...
Waiting...
...
Porting...
...




```

When the player ports into the centauri system the interface becomes completely different. Basically 0 readable english text should be printed here, it's a "corrupted" system that we're porting into. It should look like what happens when you open a binary file with a text editor.

The screen fills with ASCII blocks (▮) with an array of colors and the player navigates to each one (like a tile on a tilemap) using their arrow keys. The cursor is a blinking border around the selected block. Any key press will print a garbled error message at the bottom of the screen in red and play an error sound unless it's one of the following keys: 

q or x - exits and takes the player back to their home system. show a garbled message at the bottom of the screen in yellow with a blinking cursor at the end, before going back to the home system.
space bar - "hits" the ASCII block, degrading it slightly. 

each ASCII block has a different color that corresponds to its hardness. from left to right in RYGB, blocks take 5 -> 10 -> 25 -> 50 hits. This should also correspond to the rarity of the block, i.e red blocks are much more common than the rest. Use some sort of noise to gradate the blocks coloring nicely across screen rather than being truly random.

When an ASCII block is fully broken, it should reveal an alphanumeric character that flashes bright then dark a couple times and then disappears, locking the player's input during this time. At the bottom of the screen, a white message with a simple sound shows garbled text _except_ for collec.byt at the end of the line. If the player goes back to their home system and opens the collec.byt file, it should contain any letters retrieved from the centauri system, colored with the same color of the block that's in it.

In the 4th block the player breaks, it should display a garbled green message ending with `peek.key` in readable characters. If they go back to their home system, they will see the peek.key file in their system. opening it results in `peek added to commands`

```
> peek
'peek' command missing argument. Valid structure: peek <locked_file>

> peek collec.byt
collec.byt not locked.

> peek whoami
Valid key structure: ▮▮▮▮▮▮▮▮▮▮▮▮▮▮▮

```

Where the valid key structure's blocks are colored. This should hopefully indicate to the player that they need to collect a character in their `collec.byt` file for each character in the valid key structure, then they can open the document. Once the whoami file is peeked at, when attempting to open the file the key structure is shown, and the letters the player types in are colored if they are in the collec.byt file and white if not:

```
> open whoami

Locked. Key? ▮▮▮▮▮▮▮▮▮▮▮▮▮▮▮
> password1234ttrpg
Construct key from what file?
1 - collec.byt



```

The password does not need to be password1234ttrpg, but rather just the same characters that were uncovered in the centauri system.

Inside the `whoami` file:

```

Tu es une grenouille. 

```

Once the player opens the file, the next command prompt shouldn't show up, and instead after a 3 second pause it should print "Fin." one char at a time below and the cursor should just blink at the end and lock up the players input.
### Rules

Don't write explanatory text or instructions in the game.

Use assets from the assets/ folder in this dir for SFX, music, and any non-ascii art.

This should look and feel like a fixed width terminal with limited character and visual support. If you couldn't print it in a standard bash terminal app then don't do it in this game.

centauri and the home system should look and feel different. The home system should feel antiquated but reliable, clean, pure. centauri should feel like interacting with a rusty abandoned factory. I provided two fonts and color palettes to help in the `assets` folder. Use the CRT shader on both without changing the settings of the shader - the physical screen of the terminal the player is interacting with is not changing, but do change the size of drawn fonts, assets, whatever on the terminal screen to further separate the systems from each other.

To clarify, the entire game is the terminal. Do not allow for the player to look around outside of the computer screen and do not create a model to put the terminal screen in. The entire game window should just be as simple as a 2D terminal screen with the CRT shader applied on top.

Print one letter, one word, or one line at a time for emphasis. Use discretion to determine what formats need what (opening a file, one line at a time, error prompt one word at a time) Use a block blinking cursor to represent where the player is and draw their eye for what to do next. 

I provided some mood files to help guide the styling. Use those to understand how the terminal should look and feel. Feel free to add boot sequences as you see fit for each of the systems.
