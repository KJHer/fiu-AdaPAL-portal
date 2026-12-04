--  The showcase: the acceptance test for the project.
--
--  Opens a window, draws a bouncing square and a mouse-following
--  square into a software framebuffer, presents at ~60 Hz, prints
--  every event to stdout. Escape or the close button quits.
--  The framebuffer is reallocated whenever the window is resized.
--
--  Against the null port (CI) there is no window: the loop runs until
--  the port's synthetic Quit and the program exits 0. That is the
--  whole test: build, run, exit clean, on every port.

with Ada.Unchecked_Deallocation;
with Bedrock.Screen; use Bedrock.Screen;
with Ada.Text_IO;        use Ada.Text_IO;
with Portal;
with Portal.Backend;     use Portal.Backend;
with Portal.Framebuffer; use Portal.Framebuffer;
with Portal.Input;       use Portal.Input;

procedure Showcase is

   --  Current window size. Variables now (were constants) so they can
   --  follow resize events.
   W_Px : Natural := 640;
   H_Px : Natural := 480;

   --  Buffer's discriminants are fixed at creation, so a resize means
   --  allocating a new Buffer and freeing the old one. (Allocation lives
   --  here, not in Portal.Framebuffer, because that package is SPARK_Mode
   --  and SPARK has no access types.)
   type Buffer_Access is access Buffer;
   procedure Free is new Ada.Unchecked_Deallocation (Buffer, Buffer_Access);

   Frame : Buffer_Access :=
     new Buffer (Extent (H_Px - 1), Extent (W_Px - 1));
   Win   : Window_Id;
   OK    : Boolean;
   E     : Event;

   --  A square bouncing around
   Box_X, Box_Y   : Pixels := 100;
   Box_DX, Box_DY : Pixels := 3;
   Box_Size       : constant Extent := 48;

   Mouse : Point := (0, 0);
   Frames : Natural := 0;
   Running : Boolean := True;

   procedure Log (S : String) is
   begin
      Put_Line (S);
   end Log;

   --  Replace the framebuffer with one matching the new window size.
   procedure Resize_Frame (New_W, New_H : Natural) is
      W : constant Natural := Natural'Min (New_W, Natural (Extent'Last));
      H : constant Natural := Natural'Min (New_H, Natural (Extent'Last));
   begin
      if W = 0 or else H = 0 then
         return;               --  minimized: keep the old buffer
      end if;

      Free (Frame);
      W_Px  := W;
      H_Px  := H;
      Frame := new Buffer (Extent (H_Px - 1), Extent (W_Px - 1));

      --  Pull the box back inside a shrunken window. Clipping would keep
      --  drawing safe anyway, but a box stranded outside would trip the
      --  bounce test every frame and jitter in place.
      if Box_X + Pixels (Box_Size) > Pixels (W_Px) then
         Box_X := Pixels (W_Px) - Pixels (Box_Size);
      end if;
      if Box_Y + Pixels (Box_Size) > Pixels (H_Px) then
         Box_Y := Pixels (H_Px) - Pixels (Box_Size);
      end if;
      if Box_X < 0 then Box_X := 0; end if;
      if Box_Y < 0 then Box_Y := 0; end if;
   end Resize_Frame;

begin
   Initialize (OK);
   if not OK then
      Log ("portal: no display; nothing to show");
      Free (Frame);
      return;
   end if;

   Create_Window
     ("portal showcase", (Extent (W_Px), Extent (H_Px)), (others => <>), Win);
   if Win = No_Window then
      Log ("portal: could not create a window");
      Free (Frame);
      Finalize;
      return;
   end if;
   Set_Text_Input (Win, True);

   while Running loop
      --  Drain the queue
      loop
         Poll (E);
         exit when E.Kind = None;
         case E.Kind is
            when Quit | Window_Close =>
               Log ("quit"); Running := False;
            when Key_Down =>
               Log ("key down " & E.Key'Image & (if E.Repeat then " (repeat)" else ""));
               if E.Key = Key_Escape then
                  Running := False;
               end if;
            when Key_Up =>
               Log ("key up   " & E.Key'Image);
            when Text_Input =>
               Log ("text     '" & E.Text (1 .. E.Length) & "'");
            when Mouse_Move =>
               Mouse := E.At_Pos;
            when Mouse_Down =>
               Log ("mouse down " & E.Button'Image & " at" & E.Where.X'Image & "," & E.Where.Y'Image);
            when Mouse_Up =>
               Log ("mouse up   " & E.Button'Image);
            when Mouse_Wheel =>
               Log ("wheel" & E.Wheel_Y'Image);
            when Window_Resized =>
               Log ("resized to" & E.Size.Width'Image & "x" & E.Size.Height'Image);
               Resize_Frame (Natural (E.Size.Width), Natural (E.Size.Height));
            when others =>
               Log (E.Kind'Image);
         end case;
      end loop;

      --  Animate
      Box_X := Box_X + Box_DX;
      Box_Y := Box_Y + Box_DY;
      --  Only bounce when moving toward the wall. Without the direction
      --  test, a box resting on (or past) an edge after a resize would
      --  flip every frame and stick there.
      if (Box_X <= 0 and then Box_DX < 0)
        or else (Box_X + Pixels (Box_Size) >= Pixels (W_Px) and then Box_DX > 0)
      then
         Box_DX := -Box_DX;
      end if;
      if (Box_Y <= 0 and then Box_DY < 0)
        or else (Box_Y + Pixels (Box_Size) >= Pixels (H_Px) and then Box_DY > 0)
      then
         Box_DY := -Box_DY;
      end if;

      --  Draw
      Clear (Frame.all, (30, 30, 40, 255));
      Fill (Frame.all, ((0, 0), (Extent (W_Px), 8)), (70, 110, 200, 255));   --  top bar
      Fill (Frame.all, ((Box_X, Box_Y), (Box_Size, Box_Size)), (240, 180, 60, 255));
      Fill_Blend (Frame.all, ((Mouse.X - 16, Mouse.Y - 16), (32, 32)), (255, 80, 80, 128));

      Present (Win, Frame.all);
      Frames := Frames + 1;
      Sleep (16);
   end loop;

   Log ("frames:" & Frames'Image);
   Destroy_Window (Win);
   Free (Frame);
   Finalize;
end Showcase;
