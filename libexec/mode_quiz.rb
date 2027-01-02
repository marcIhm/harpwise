#
# Mode quiz with its different flavours
#

module ModeQuiz
  extend self

  def do_quiz to_handle
    unless $other_mode_saved[:conf]
      print "\n\e[2mType is #{$type}, key of #{$key}.\e[0m"
      puts "\e[?25l"  ## hide cursor
    end

    flavour = nil

    #
    # Handle Signals
    #
    %w[TSTP QUIT].each do |sig|
      Signal.trap(sig) do
        # do some actions of at_exit-handler here
        Interact::sane_term
        puts "\e[#{$lines[:message_bottom]}H\e[0m\e[K"
        puts "\e[0m\e[34m ... quiz start over ... \e[0m\e[K"
        puts "\e[K"
        File.write($pers_file, JSON.pretty_generate($pers_data) + "\n") if $pers_file && $pers_data.keys.length > 0 && $pers_fingerprint != $pers_data.hash
        ENV['HARPWISE_RESTARTED'] = 'yes'
        exec($full_command_line)
      end
    end

    inherited = ENV['HARPWISE_INHERITED_FLAVOUR_COLLECTION']

    if ENV['HARPWISE_RESTARTED']
      Text::do_animation 'quiz', $term_height - $lines[:comment_tall] - 1
      puts "\e[0m\e[2mStarting over with a different flavour due to signal \e[0m\e[32mctrl-z\e[0m\e[2m (quit, tstp).\e[0m"
    else
      Text::animate_splash_line
      puts "\e[2mPlease note, that when playing holes, the normal play-controls\n(e.g. space or 'h') are available but not advertised.\e[0m"
      puts "\e[2mTo start over issue signal \e[0m\e[32mctrl-z\e[0m\e[2m (quit, tstp) \e[0m\e[32mat any time\e[0m"
    end
    puts
    sleep 0.1

    #
    # process any arguments passed in as to_handle
    #
    $num_quiz_replay_explicit = false
    if $extra == 'replay'
      if to_handle.length == 1
        err "'harpwise quiz replay' requires an integer argument, not: #{to_handle[0]}" unless to_handle[0].match(/^\d+$/)
        $num_quiz_replay = to_handle[0].to_i
        $num_quiz_replay_explicit = true
      elsif to_handle.length > 1
        err "'harpwise quiz replay' allows only one argument, but not: #{to_handle}"
      end
    elsif $extra == 'hit-from-off'
      to_handle.each do |hole|
        err "Argument '#{hole}' is none of  #{$harp_holes.join(' ')}" unless $harp_holes.include?(hole)
      end
      HitFromOff.class_variable_set(:@@explicit_choices, to_handle)
    elsif to_handle.length > 0
      Util::err_args_not_allowed(to_handle)
    end
    $num_quiz_replay ||= { easy: 4, hard: 8 }[$opts[:difficulty]]


    #
    # Get Flavour, inherited comes from previous invocation before ctrl-z (if any)
    #
    $quiz_flavour = get_accepted_flavour_from_extra(inherited) unless $other_mode_saved[:conf]

    # for listen-perspective, dont show solution immediately
    $opts[:comment] = :holes_some
    $opts[:immediate] = false


    # Actually start different quiz cases; First some special flavours (e.g. replay), that
    # work with the view user-playing and have their own methods of checking the
    # answer. Then keep-tempo, which is special altogether and finally the generic
    # case, which presents a list of choices.

    # Describing the question is done here for the first question, i.e. before the actual
    # view starts. But from the second question on it is done in mode_licks.rb

    # these flavours hand over to mode_licks
    if %w(replay play-scale play-inter play-shifted hit-from-off).include?($quiz_flavour)

      $msgbuf.print ["Type 'H' or '4' for quiz-hints, RETURN for next question,",
                     'or issue signal ctrl-z (quit, tstp) for another flavour'], 3, 5
      back_to_comment_after_mode_switch
      instance = $quiz_flavour2class[$quiz_flavour].new(true)
      instance.announce_before

      # specifics for some of the flavours
      case $quiz_flavour
      when 'play-inter'
        $hole_ref = instance.inter[0]
      when 'hit-from-off'
        $opts[:comment] = :holes_all
      end

      # never come back
      ModeLicks::do_licks_or_quiz(quiz_instance: instance)
      
    # keep-tempo implements its own, infinite loop
    elsif $quiz_flavour == 'keep-tempo'

      first = true
      loop do
        catch :AGAIN do
          keep = KeepTempo.new(false)
          keep.set_params if first
          loop do
            Interact::handle_win_change if $ctl_sig_winch
            keep.issue_question
            unless keep.play_and_record
              puts
              puts Text::get_dim_hline
              puts "\nChoosing new parameters."
              $opts[:difficulty] = ( rand(100) > $opts[:difficulty_numeric] ? :easy : :hard )
              keep.set_params
              keep.clear_history
              throw :AGAIN
            end
            keep.extract_beats
            keep.show_history
            puts
            puts Text::get_dim_hline
            puts
            puts "\e[0mWhat's next?"
            puts
            puts "\e[0m\e[32mPress         any key    to redo with the current set of parameters or\n     TAB or BACKSPACE    for a new set ...\e[0m"
            Interact::drain_chars
            char = Interact::one_char
            puts
            if char != 'TAB' && char != 'BACKSPACE'
              puts "Same parameters \e[2magain.\e[0m"
            else
              puts 'New parameters.'
              $opts[:difficulty] = ( rand(100) > $opts[:difficulty_numeric] ? :easy : :hard )
              keep.set_params
              keep.clear_history
            end
            puts
            sleep 0.2
          end
        end
      end

    # Generic flavour, handled by the standard interface
    elsif $quiz_flavour2class[$quiz_flavour]

      first_round = true
      loop do  ## every new question
        catch :next do
          sleep 0.1
          puts
          flavour = $quiz_flavour2class[$quiz_flavour].new(first_round)
          flavour.selfcheck
          first_round = false
          loop do  ## repeats of question
            catch :reissue do
              Interact::handle_win_change if $ctl_sig_winch
              flavour.issue_question
              sleep 0.1
              loop do  ## repeats of asking for answer
                catch :reask do
                  throw flavour.get_and_check_answer
                end
              end
            end
          end
        end
      end

    else

      raise "Internal error: #{$quiz_flavour}, #{$quiz_flavour2class}"

    end
  end

  def get_random_interval_as_holes_etc sorted: false
    # Find description of returned structure at end
    
    # favour lower holes
    all_holes = ($harp_holes + Array.new(6, $harp_holes[0..$harp_holes.length / 2])).flatten.shuffle
    loop do
      raise 'Internal error: no more holes to try' if all_holes.length == 0

      holes_inter = [all_holes.shift, nil]
      $intervals_quiz[$opts[:difficulty]].clone.shuffle.each do |inter|
        holes_inter[1] = $semi2hole[$harp[holes_inter[0]][:semi] + inter]
        next unless holes_inter[1]

        if rand > 0.8 && !sorted
          holes_inter.rotate!
          holes_inter << -inter
        else
          holes_inter << inter
        end
        holes_inter << $intervals[inter][0]
        # some compositions for consistency and convenience
        holes_inter << holes_inter[0] +
                       ' ' + ( holes_inter[2] > 0 ? 'up' : 'down' ) + ' ' +
                       holes_inter[3] + ( ' (%+dst)' % holes_inter[2] )
        holes_inter << $quiz_interval2song[holes_inter[2].abs].sample
        # 0,1: holes,
        #   2: numerical semitone-interval with sign
        #   3: interval long name
        #   4: text-description, e.g. '+1 ... up ... maj Third'
        #   5: mnemonic song
        return holes_inter
      end
    end
  end

  def stand_out text, all_green: false, turn_red: nil
    print "\e[32m" if all_green
    lines = text.lines.map(&:chomp)
    maxl = lines.map(&:length).max
    puts '  +-' + ( '-' * maxl ) + '-+'
    lines.each do |l|
      sleep 0.05
      ll = if turn_red && md = l.match(/^(.*)(\b#{turn_red}\b)(.*)$/)
             md[1] + "\e[31m" + md[2] + "\e[0m" + md[3] + (' ' * (maxl - l.length))
           else
             ( "%-#{maxl}s" % l )
           end
      puts "  | #{ll} |"
    end
    puts '  +-' + ( '-' * maxl ) + '-+'
    sleep 0.05
    print "\e[0m"
  end

  # map key of harp to key of song (2nd position, 7 semitones)
  def get_harp2song basic_set: false
    harps = if basic_set
              $common_harp_keys
            else
              $all_harp_keys
            end
    harp2song = Hash.new
    harps.each do |harp|
      # add octave number 4, map to second position by adding 7
      # semitones, and remove octave number again
      harp2song[harp] = Theory::semi2note(Theory::note2semi(harp + '4') + 7)[0..-2].downcase
    end
    harp2song
  end

  def key2semi key
    semi = Theory::note2semi(key.downcase + '4')
    semi += 12 if semi < Theory::note2semi('gf4')
    semi
  end

  def quiz_generate_tempo prefix, bpm, num, frac_sound
    secs_per_beat = 60.0 / bpm
    len_sound = secs_per_beat * frac_sound
    len_silence = secs_per_beat * ( 1.0 - frac_sound )
    pluck = "#{$dirs[:tmp]}/pluck.wav"
    silence = "#{$dirs[:tmp]}/silence.wav"
    result = "#{$dirs[:tmp]}/#{prefix}.wav"

    Util::sys "sox -q -n #{pluck} synth %.2f pluck %%#{$harp[$typical_hole][:semi]}" % len_sound, $sox_fail_however
    Util::sys "sox -q -n #{silence} trim 0.0 %2f" % len_silence, $sox_fail_however
    pieces = Array.new(num - 1, [pluck, silence]).flatten
    pieces << pluck
    len_total = ( num - 1 ) * ( len_sound + len_silence ) + len_sound
    Util::sys "sox #{pieces.join(' ')} #{result}", $sox_fail_however
    [result, len_total]
  end

  # $extra may contain meta-keywords like 'choose'; flavour only real
  # flavours like 'hear-scale'
  def get_accepted_flavour_from_extra inherited
    flavour,
    collection = if inherited
                   # we only ever inherit (from previous invocations) a collection; never a
                   # specific flavour
                   [ModeQuiz::get_random_flavour(inherited), inherited]
                 elsif $extra == 'choose'
                   choose_flavour_or_collection('all')
                 elsif $extra == 'last'
                   [$pers_data['quiz_flavour_last'], 'all']
                 elsif %w[ran random].include?($extra)
                   # this handles 'ran' and 'random' as synonyms for
                   # 'all' (which itself is handled above)
                   [nil, 'all']
                 elsif $quiz_coll2flavs[$extra]
                   # a flavour collection
                   [nil, $extra]
                 elsif $quiz_coll2flavs['all'].include?($extra)
                   # a specific flavour
                   [$extra, 'all']
                 else
                   raise "Internal error: #{$extra}"
                 end

    first_iteration = true

    # loop until chosen flavour is accepted; endless loop, left via
    # return
    loop do
      # maybe user has chosen a collection (above or in previous iteration)
      if $quiz_coll2flavs[flavour]
        collection = flavour
        flavour = nil
      end

      # remember collection for maybe restart
      ENV['HARPWISE_INHERITED_FLAVOUR_COLLECTION'] = collection

      flavour ||= ModeQuiz::get_random_flavour(collection)
      $pers_data['quiz_flavour_last'] = flavour

      # now we have a valid flavour, so inform user and get confirmation
      puts
      unless first_iteration
        puts Text::get_dim_hline
        puts
      end
      has_issue_question = $quiz_flavour2class[flavour].method_defined?(:issue_question)
      describe_flavour flavour, has_issue_question
      if has_issue_question
      # describe_difficulty will be done in issue_question
      else
        # these flavours will switch to listen perspective
        puts
        print "  \e[2m"
        print 'First ' + $quiz_flavour2class[flavour].describe_difficulty
        puts "\e[0m"
        sleep 0.1
      end
      puts

      # ask for user feedback
      puts "\e[32mPress any key to start\e[0m\e[2m,\nBACKSPACE or ctrl-z for another random flavour (#{collection}) or\nTAB to choose a flavour or collection explicitly ...\e[0m"
      char = Interact::one_char
      if char == 'BACKSPACE'
        flavour = nil
        puts "\e[2mAnother flavour at random ...\e[0m"
      elsif char == 'TAB'
        puts "\e[2mChoose a different flavour ...\e[0m"
        flavour, collection = choose_flavour_or_collection(collection)
      else
        puts "\e[2mFlavour accepted.\e[0m"
        return flavour
      end
      puts
      first_iteration = false
      # next loop iteration
    end
  end

  def choose_flavour_or_collection collection
    choices = $quiz_coll2flavs[collection]
    answer = nil
    loop do
      Choose::prepare_for
      answer = Choose::choose_interactive("Please choose among #{choices.length} (#{collection}) flavours and #{$quiz_coll2flavs.keys.length} collections:",
                                          [choices, ';COLLECTIONS->',
                                           $quiz_coll2flavs.keys,
                                           'describe-all'].flatten) do |tag|
        if tag == 'describe-all'
          'Describe all flavours and flavour collections in detail'
        elsif $quiz_coll2flavs[tag]
          make_extra_desc_short(tag, "Flavour collection '#{tag}' (#{$quiz_coll2flavs[tag].length})")
        else
          make_extra_desc_short(tag, "Flavour '#{tag}'")
        end
      end || collection
      Choose::clean_up
      if answer == 'describe-all'
        puts "The #{$extras_joined_to_desc[:quiz].length} available flavours and flavour-collections:"
        puts
        puts Util::get_extra_desc_all.join("\n")
        puts
        puts "\e[2mPress any key to choose again ...\e[0m"
        Interact::one_char
        redo
      end

      return [nil, answer] if $quiz_coll2flavs[answer]


      return [answer, collection]
    end
  end

  def get_random_flavour collection
    choices = $quiz_coll2flavs[collection]
    puts "\e[2mChoosing a random flavour, 1 out of #{choices.length} (#{collection}).\e[0m"
    sleep 0.1
    rand_flavours_last = $pers_data['quiz_rand_flavours_last'] || []
    try_flavour = nil
    choices = choices.shuffle
    loop do
      try_flavour = choices.shift
      break if !rand_flavours_last.include?(try_flavour) || choices.length == 0
    end
    rand_flavours_last << try_flavour
    rand_flavours_last.shift if rand_flavours_last.length > 4
    $pers_data['quiz_rand_flavours_last'] = rand_flavours_last
    try_flavour
  end

  def back_to_comment_after_mode_switch
    return unless $other_mode_saved[:conf]

    Interact::clear_area_comment
    puts "\e[#{$lines[:comment_tall]}H"
  end

  def choose_and_play_answer_scale
    puts 'For help, choose one of the answer-scales to be played:'
    Choose::prepare_for
    answer = Choose::choose_interactive('Scale to compare:', @choices.map {|s| "compare-#{s}"}) do |tag|
      "#{@help_head} #{tag_desc(tag)}"
    end
    Choose::clean_up
    if answer
      scale = answer.gsub('compare-', '')
      puts "\e[2mPlaying scale \e[0m\e[34m#{scale}\e[0m\e[2m with \e[0m\e[34m#{@scale2holes[scale].length}\e[0m\e[2m holes."
      play_hons(hons: @scale2holes[scale], hide: @state[:hide_holes])
    else
      puts "\nNo scale selected to play.\n\n"
    end
    puts "\n\e[2mDone with compare, BACK to original question.\e[0m"
  end

  def re_calculate_quiz_difficulty
    $opts[:difficulty] = ( rand(100) > $opts[:difficulty_numeric] ? :easy : :hard)
    return if $num_quiz_replay_explicit

    nqr = case $quiz_flavour
          when 'play-shifted'
            $opts[:difficulty] == :easy  ?  3  :  6
          when 'replay'
            $opts[:difficulty] == :easy  ?  4  :  8
          end
    $num_quiz_replay = nqr if nqr
  end

  def make_extra_desc_short extra, head
    desc_lines = Util::get_extra_desc_single(extra)
    head += " (#{desc_lines[0].gsub(' ', '')})" if desc_lines[0] != extra
    head += ': '
    head + desc_lines[1..-1].join(' ')
  end

  def describe_flavour flavour, has_issue_question
    print "Quiz Flavour is:   \e[34m#{flavour}\e[0m       "
    if @key_contributes_to_solution != :part_of_solution
      puts "\e[2m(key of #{$key})"
    else
      puts
    end
    print "\e[0m"
    puts "switches \e[2m>>>> to full listen-perspective\e[0m" unless has_issue_question
    sleep 0.05
    puts
    sleep 0.05
    puts Util::get_extra_desc_single(flavour)[1..-1]
             .map {|l| '  ' + l + "\n"}
             .join.chomp +
         ".\n"
  end

  def print_intervals_etc
    puts 'Printing intervals semitones and names as well as a mnemonic song:'
    puts "\e[2m"
    $intervals_quiz[$opts[:difficulty]].each do |st|
      puts "  \e[0m\e[32m%3dst\e[0m: #{$intervals[st][0]}" % st
      puts "\e[2m         " + $quiz_interval2song[st].sample
    end
    puts "\e[0m"
  end

  # will be populated by class-definitions (with flavours and tags) and
  # reworked in config.rb into $quiz_flav2tag and $quiz_tag2flav
  $q_class2colls = Hash.new

  class Flavour
    # Not an instance variable, because we want to be free to create a new instance on every
    # round
    @@prevs = Array.new

    def initialize _first_round
      @state = Hash.new
      @state_orig = @state.clone
      @@hole_sets_names = %w[blow-low draw-low]
      # default: dont try uncommon keys, may be overriden per flavour
      @difficulty_to_key_set = { easy: $common_harp_keys, hard: $common_harp_keys }
      # see selfcheck for allowed values
      @key_contributes_to_solution = :not_relevant
      @samples_needed = true
    end

    def selfcheck
      return if %i[not_relevant broader_coverage part_of_solution].include?(@key_contributes_to_solution)

      raise "Internal error: #{@key_contributes_to_solution}"
    end

    def get_and_check_answer
      Choose::prepare_for
      all_helps = ['.help-narrow', 'not_defined', 'not_defined']
      all_choices = [',again', @choices, ';controls-and-help->', ',solve', ',skip', ',describe', all_helps[0]].flatten
      choices_desc = { ',again' => 'Repeat question',
                       ',solve' => 'Give solution and go to next question',
                       ',skip' => 'Give solution and Skip to next question without extra info',
                       ',describe' => 'Repeat initial description of flavour',
                       all_helps[0] => 'Remove some solutions, leaving less choices' }

      [help2_desc, help3_desc, help4_desc, help5_desc, help6_desc, help7_desc].each_with_index do |desc, idx|
        next unless desc

        all_choices << desc[0]
        choices_desc[desc[0]] = desc[1]
        all_helps[idx + 1] = desc[0]
      end
      answer = Choose::choose_interactive(@prompt, all_choices) do |tag|
        choices_desc[tag] ||
          ( tag_desc(tag) && "#{@help_head} #{tag_desc(tag)}" ) ||
          "#{@help_head} #{tag}"
      end
      Choose::clean_up
      # @solution might be string or array
      if [@solution].flatten.include?(answer)
        if respond_to?(:after_solve)
          ModeQuiz::stand_out "Yes, '#{answer}' is RIGHT!\n\nSome extra info below.", all_green: true
          after_solve
        else
          ModeQuiz::stand_out "Yes, '#{answer}' is RIGHT!", all_green: true
        end
        puts
        return next_or_reissue_and_set_key_plus_difficulty
      end
      case answer
      when nil
        ModeQuiz::stand_out "No input or invalid key?\nPlease try again or\nterminate with ctrl-c ..."
        :reask
      when ',again'
        ModeQuiz::stand_out 'Asking question again.'
        puts
        :reissue
      when ',solve', ',skip'
        sol_text = if @solution.is_a?(Array) && @solution.length > 1
                     "  any of  #{@solution.join(',')}"
                   else
                     "        #{[@solution].flatten[0]}"
                   end
        if answer != ',skip' && respond_to?(:after_solve)
          ModeQuiz::stand_out "The correct answer is:\n\n#{sol_text}\n\nSome extra info below."
          after_solve
        else
          ModeQuiz::stand_out "The correct answer is:\n\n#{sol_text}\n"
        end
        puts
        next_or_reissue_and_set_key_plus_difficulty
      when ',describe'
        has_issue_question = $quiz_flavour2class[$quiz_flavour].method_defined?(:issue_question)
        ModeQuiz::describe_flavour $quiz_flavour, has_issue_question
        :reask
      when all_helps[0]
        if @choices.length > 1
          ModeQuiz::stand_out 'Removing some choices.'
          orig_len = @choices.length
          while @choices.length > orig_len / 2
            idx = rand(@choices.length)
            next if @choices[idx] == @solution

            @choices.delete_at(idx)
          end
        else
          ModeQuiz::stand_out "There is only one choice left;\nit should be pretty easy by now.\nYou may also choose 'SOLVE' ..."
        end
        :reask
      when all_helps[1]
        help2
        :reask
      when all_helps[2]
        help3
        :reask
      when all_helps[3]
        help4
        :reask
      when all_helps[4]
        help5
        :reask
      when all_helps[5]
        help6
        :reask
      when all_helps[6]
        help7
        :reask
      else
        ModeQuiz::stand_out "Sorry, your answer '#{answer}' is wrong\nplease try again ...", turn_red: 'wrong'
        @choices.delete(answer)
        :reask
      end
    end

    def self.difficulty_head
      "difficulty is \e[0m\e[34m#{$opts[:difficulty].upcase}\e[0m\e[2m"
    end

    def play_hons hide: nil, reverse: false, hons: nil, newline: true
      hons ||= @holes
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      puts if newline
      ::Players::play_holes_or_notes_and_handle_kb(reverse ? hons.reverse : hons, hide: [hide, :help])
      Interact::make_term_cooked
    end

    def recharge
      @choices = @choices_orig.clone
      @state = @state_orig.clone
    end

    def help2_desc
      nil
    end

    def help3_desc
      nil
    end

    def help4_desc
      nil
    end

    def help5_desc
      nil
    end

    def help6_desc
      nil
    end

    def help7_desc
      nil
    end

    def tag_desc _tag
      nil
    end

    def after_solve_interval
      puts
      print "\e[0mHoles as notes:   \e[2m"
      print @holes.map {|h| "#{h} = #{$hole2note[h]}"}.join(',   ')
      puts "\e[0m"
      puts
      puts "Mnemonic songs are:  \e[2m"
      $quiz_interval2song[@dsemi.abs].each do |song|
        puts '   ' + song
      end
      puts "\e[0m"
      printf "Playing interval of %+dst:\n", @dsemi
      play_hons
    end

    # only called from get_and_check_answer
    def next_or_reissue_and_set_key_plus_difficulty
      puts
      puts Text::get_dim_hline
      puts
      puts "\e[0mWhat's next?"
      puts
      print "\e[32m\e[92mAny key\e[32m for next   \e[34m#{$quiz_flavour}\e[32m   "
      if @key_contributes_to_solution == :part_of_solution
        print( $opts[:keep_key] ? "with the same key of #{$key}" : 'with a new random key' )
        puts "  (\e[92mTAB\e[32m for menu)"
      else  ## :broader_coverage or :not_relevant
        puts "   \e[92mTAB\e[32m for key-menu"
      end
      puts "\e[92mBACKSPACE\e[32m to re-ask this one      \e[92mctrl-z\e[32m for a different flavour\e[0m"
      char = Interact::one_char
      puts
      if char == 'BACKSPACE'
        puts 'Same question again.'
        puts
        sleep 0.2
        recharge
        return :reissue
      end

      ModeQuiz::re_calculate_quiz_difficulty

      if char == 'TAB'
        done = false
        begin
          ['',
           "How to handle key?\n\e[2mpress:\e[0m",
           "\e[92m        SPACE\e[32m   to continue with key unchanged",
           "\e[92m          TAB\e[32m   for a new random key",
           "\e[92m    BACKSPACE\e[32m   for initial key of #{$key_initial}",
           "\e[92m            k\e[32m   to toggle option '--keep-key' (now \e[92m#{$opts[:keep_key] ? 'ON' : 'OFF'}\e[32m) and ask again",
           "\e[92m       RETURN\e[32m   to change key by menu"].each do |line|
            puts line
            sleep 0.02
          end
          puts "\e[0m"
          char2 = Interact::one_char
          case char2
          when ' '
            if @key_contributes_to_solution == :part_of_solution
              puts 'Keeping current key'
            else
              puts "Keeping current key of \e[32m#{$key}\e[0m"
            end
            done = true
          when 'TAB'
            change_key
            done = true
          when 'BACKSPACE'
            change_key(key: $key_initial, silent: true)
            puts "Changed key to initial value \e[32m#{$key_initial}\e[0m."
            done = true
          when 'k'
            $opts[:keep_key] = !$opts[:keep_key]
            puts "Toggled option \e[92m" + ( $opts[:keep_key] ? 'ON' : 'OFF' ) + "\e[0m."
          when 'RETURN'
            Choose::prepare_for
            UserPlaying::do_change_key
            Choose::clean_up
            Cfg::set_global_vars_late
            Cfg::set_global_musical_vars shortcut_licks: true
            puts "Changed key to   \e[92m#{$key}\e[0m"
            done = true
          else
            puts "Invalid key: #{char2}"
          end
        end while !done
      end
      if char != 'TAB'
        if @key_contributes_to_solution == :part_of_solution
          unless $opts[:keep_key]
            change_key(silent: true)
            puts 'New question and new key.'
          end
        elsif @key_contributes_to_solution == :broader_coverage
          puts "New question but same key of #{$key}."
        else ## :not_relevant
        end
      end
      puts
      sleep 0.2
      :next
    end

    # only used in some flavours
    def print_chart_notes spread: nil, hide: nil, mark: nil
      chart = $charts[:chart_notes]
      chart.each_with_index do |row, _ridx|
        spread_in_row = row[0..-2].any? {|c| spread && spread == c.strip.gsub(/\d+/, '')}
        print '  '
        row[0..-2].each_with_index do |cell, _cidx|
          hcell = ' ' * cell.length
          hcell[hcell.length / 2] = ( spread_in_row ? '-' : '?' )
          cell_sg = cell.strip.gsub(/\d+/, '')
          print(
            if spread_in_row
              if rand > 0.7 || cell_sg == spread
                "\e[34m#{hcell}\e[0m"
              else
                cell
              end
            elsif cell_sg == hide
              "\e[34m#{hcell}\e[0m"
            elsif cell_sg == mark
              "\e[34m#{cell}\e[0m"
            else
              cell
            end
          )
        end
        puts "\e[0m\e[2m#{row[-1]}\e[0m"
      end
    end

    # only used in some flavours
    def print_mapping hide_note: nil, color: true, no_notes: false, no_semis: false, sets: nil
      cdim, cbright = if color
                        ["\e[34m", "\e[94m"]
                      else
                        ["\e[2m", "\e[0m"]
                      end
      semi_min = @@hole_sets_names.map {|d| $named_hole_sets[d]}.flatten
                                  .map {|h| $harp[h][:semi]}.min
      (sets || @@hole_sets_names).each_with_index do |desc, idx|
        nmd_holes = $named_hole_sets[desc]
        raise "Internal error: no named holes for '#{desc}'" unless nmd_holes && nmd_holes.length > 0

        holes = nmd_holes.map {|h| "#{h}  "}
        notes = nmd_holes.map do |h|
          n = $harp[h][:note].gsub(/\d+$/, '')
          n = '?' if hide_note && n == hide_note
          "#{n.rjust(3)}  "
        end
        semis = nmd_holes.map {|h| '%+dst  ' % ( $harp[h][:semi] - semi_min )}
        maxlen = (holes + notes + semis).map(&:length).max

        puts "#{cdim}  holes '#{desc}':#{cbright}"
        pr_in_cols(holes.map {|x| x.rjust(maxlen)})

        unless no_notes
          puts "#{cdim}  notes:#{cbright}"
          pr_in_cols(notes.map {|x| x.rjust(maxlen)})
        end

        unless no_semis
          puts "#{cdim}  semis to first:#{cbright}"
          pr_in_cols(semis.map {|x| x.rjust(maxlen)})
        end

        puts if idx == 0
      end
    end

    # only used in some flavours
    def pr_in_cols cells
      head = '        '
      print head
      column = head.length
      cells.each do |cell|
        if column + cell.length > $term_width - 2
          puts
          print head
          column = head.length
        end
        print cell
      end
      puts
    end

    #
    # Some methods, that are only used in some flavours
    #

    def change_key silent: false, key: nil
      $key = key || ( @difficulty_to_key_set[$opts[:difficulty]] - [$key] ).sample
      $samples_needed = @samples_needed
      Cfg::set_global_vars_late
      Cfg::set_global_musical_vars
      return if silent

      if @key_contributes_to_solution == :part_of_solution
        puts 'New key.'
      elsif @key_contributes_to_solution == :broader_coverage
        puts "New key of #{$key}."
      else
        # no output
      end
      puts
    end

    def print_chart_holes_as_semitones
      chart = Cfg::get_chart_with_intervals(prefer_names: false, ref: @holes[0])
      chart.each_with_index do |row, _ridx|
        print '  '
        row[0..-2].each_with_index do |cell, _cidx|
          print cell
        end
        puts "\e[0m\e[2m#{row[-1]}\e[0m"
      end
    end

    def print_chart_holes_as_notes
      notes = @holes.map {|h| $hole2note[h]}
      chart = $charts[:chart_notes]
      chart.each_with_index do |row, _ridx|
        print '  '
        row[0..-2].each_with_index do |cell, _cidx|
          if notes.include?(cell.strip)
            print "\e[34m#{cell}\e[0m"
          else
            print cell
          end
        end
        puts "\e[0m\e[2m#{row[-1]}\e[0m"
      end
    end

    # For convenience: class method as instance method too
    def describe_difficulty
      self.class.describe_difficulty
    end

    def quiz_hint_in_user_playing_loop_std solve_text, item, holes, hide, offer_disp = false
      choices2desc = { ',solve-print' => "Solve: Print #{item}, but keep current question",
                       '.help-play' => "Play #{item}, so that you may replay it" }
      choices2desc['.help-display'] = 'Switch display to show intervals' if offer_disp
      answer = Choose::choose_interactive($resources[:quiz_hints] % $quiz_flavour,
                                          choices2desc.keys + [$resources[:just_type_one]]) {|tag| choices2desc[tag]}
      Interact::clear_area_comment
      Interact::clear_area_message
      case answer
      when ',solve-print'
        puts "\e[#{$lines[:comment_tall]}H"
        puts "\e[0mSolution:"
        print solve_text
        puts "\n\n\e[0m\e[2m#{$resources[:any_key]}"
        $ctl_kb_queue.clear
        $ctl_kb_queue.deq
      when '.help-play'
        puts "\e[#{$lines[:comment] + 1}H"
        puts "Help: Playing #{item}"
        $ctl_kb_queue.clear
        puts
        ::Players::play_holes_or_notes_and_handle_kb(holes, hide: [hide, :help])
        sleep 1
      when '.help-display'
        $opts[:display] = :chart_intervals
        $msgbuf.print 'Changed display, so that you may spot the solution', 6, 8, :quiz_help
      end
      Interact::clear_area_comment
      Interact::clear_area_message
    end    
  end

  #
  # The 20ish classes for the various quiz flavours
  #

  # A few flavours (following immediately below, e.g. replay) use variations in
  # mode_lick; these are instanciated once and reused as long as the flavour is active; they
  # only refresh their content on each round.
  #
  # Most other flavours use the common multiple-choice interface; they are instanciated new
  # on every question. keep-tempo finally has its very own loop altogether.

  class Replay < Flavour
    $q_class2colls[self] = %w[mic]

    def self.describe_difficulty
      if $num_quiz_replay_explicit
        "number of holes to replay is #{$num_quiz_replay} (explicitly set)"
      else
        Flavour.difficulty_head + ", number of holes to replay is #{$num_quiz_replay}"
      end
    end

    def initialize _first_round
      super _first_round
      choose_sample($num_quiz_replay)
    end

    def announce_before
      puts
      puts "\e[34mNumber of holes to replay is: #{$num_quiz_replay}\e[0m"
      puts "\n\n\n"
    end

    def prepare_for_loop to_play, first_round
      choose_sample($num_quiz_replay) unless first_round
      to_play.set_all_wanted @holes
      
      if $ctl_mic[:change_num_quiz_replay]
        ModeLicks::read_and_set_num_quiz_replay
        $num_quiz_replay_explicit = true
        $ctl_mic[:change_num_quiz_replay] = false
      end
    end

    def mission idx, to_play
      "Play note \e[32m#{idx + 1}\e[0m of #{to_play[:all_wanted].length} you have heard!"
    end
    
    def write_hist to_play
      Util::write_history('replay', 'random', to_play[:all_wanted])
    end

    def hint_in_view 
      solve_text = "\e[0mHoles  \e[34mto replay\e[0m  are:\n\n\n" +
                   "\e[32m       #{@holes.join('  ')}"
      quiz_hint_in_user_playing_loop_std(solve_text, 'sequence', @holes, :all)
    end

    def choose_sample num
      # construct chains of holes within scale and added scale
      holes = Array.new
      what = Array.new(num)
      rnd = rand
      # favor lower starting notes
      if rnd > 0.7
        holes[0] = $all_scales_holes[0..$all_scales_holes.length / 2].sample
        what[0] = :start_sample_from_lower_scale
      elsif rnd > 0.4
        holes[0] = $all_scales_holes.sample
        what[0] = :start_sample_from_scale
      else
        holes[0] = $hole_root
        what[0] = :start_root
      end

      for i in (1..num - 1)
        tries = 0
        if rand > 0.5
          what[i] = :middle_nearby_hole
          begin
            try_semi = $harp[holes[i - 1]][:semi] + rand(-6..6)
            tries += 1
            break if tries > 100
          end until $semi2hole[try_semi]
          holes[i] = $semi2hole[try_semi]
        else
          what[i] = :middle_interval
          begin
            # semitone distances 4,7,10 and 12 are major third, perfect
            # fifth, flat seventh and octave respectively
            try_semi = $harp[holes[i - 1]][:semi] + $std_semi_shifts.sample
            tries += 1
            break if tries > 100
          end until $semi2hole[try_semi]
          holes[i] = $semi2hole[try_semi]
        end
      end

      if $used_scales.length > 1
        # (randomly) replace notes with added ones and so prefer them
        for i in (1..num - 1)
          if rand >= 0.6
            holes[i] = ModeLicks::nearest_hole_with_flag(holes[i], :added)
            what[i] = :middle_nearest_hole_from_added_scale
          end
        end
      end

      # (randomly) make last note a root note
      if rand >= 0.6
        holes[-1] = ModeLicks::nearest_hole_with_flag(holes[-1], :root)
        what[-1] = :end_nearest_root
      end

      for i in (1..num - 1)
        # make sure, there is a note in every slot
        unless holes[i]
          holes[i] = $all_scales_holes.sample
          what[i] = :middle_end_fallback
        end
      end

      @holes = holes
    end
  end

  class PlayScale < Flavour
    $q_class2colls[self] = %w[mic scales]

    attr_accessor :scale_name
    
    def self.describe_difficulty
      HearScale.describe_difficulty
    end
    
    def initialize _first_round
      super _first_round
      choose_scale
    end

    def announce_before
      puts
      puts "\e[34mScale to play is:\n-----------------"
      puts
      Text::do_figlet_unwrapped @scale_name, 'smblock'
      puts "\e[0m"
      puts
      sleep 2
    end

    def prepare_for_loop to_play, first_round
      choose_scale unless first_round
      to_play.set_all_wanted @holes

      unless first_round
        Interact::clear_area_comment
        print "\e[#{$lines[:comment]}H\e[0m\e[34m"
        Text::do_figlet_unwrapped @scale_name, 'smblock'
        sleep 2
      end
    end

    def mission idx, to_play
      "Play scale #{@scale_name}, #{$scale2count[@scale_name]} holes, #{to_play[:all_wanted][0]} and on"
    end
      
    def write_hist to_play
      Util::write_history('play-scale', @scale_name, to_play[:all_wanted])
    end
              
    def hint_in_view
      solve_text = "\e[0mScale  \e[34m#{@scale_name}\e[0m  is:\n\n\n" +
                   "\e[32m       #{@holes.join('  ')}"
      quiz_hint_in_user_playing_loop_std(solve_text, 'scale', @holes, :all)
    end

    def choose_scale
      begin
        @scale_name = $all_quiz_scales[$opts[:difficulty]].sample
      end while @@prevs.include?(@scale_name)
      @@prevs << @scale_name
      @@prevs.shift if @@prevs.length > 2
      @holes = Cfg::read_and_parse_scale_simple(@scale_name, $harp)[0]
    end
  end

  class PlayInter < Flavour
    $q_class2colls[self] = %w[mic inters]

    attr_accessor :inter

    def self.describe_difficulty
      AddInter.describe_difficulty
    end
    
    def initialize _first_round
      super _first_round
      choose_inter
    end

    def announce_before
      puts
      puts "\e[34mInterval to play is:\e[0m"
      puts
      puts
      puts "\e[94m   #{@inter[4]}\e[34m"
      puts
      puts
      puts "The same as (upward) in song:  \e[94m" + @inter[5] + "\e[0m"
      puts
      sleep 2
    end

    def prepare_for_loop to_play, first_round
      choose_inter unless first_round
      to_play.set_all_wanted inter[0..1]

      $hole_ref = inter[0]
      unless first_round
        Interact::clear_area_comment
        print "\e[#{$lines[:comment]}H\e[0m\e[32m"
        announce_before
      end
    end

    def mission idx, to_play
      "Play inter #{@inter[4]}; #{@inter[5]}"
    end
    
    def write_hist to_play
      Util::write_history('play-inter', @inter[3], to_play[:all_wanted])
    end
    
    def hint_in_view
      solve_text = "\e[0mInterval  \e[34m#{@inter[4]}\e[0m  is:\n\n\n" +
                   "\e[32m                #{@inter[0]}  to  #{@inter[1]}"
      quiz_hint_in_user_playing_loop_std(solve_text, 'interval', [@inter[0], @inter[1]], @inter[1], true)
    end

    def choose_inter
      begin
        @inter = ModeQuiz::get_random_interval_as_holes_etc
      end while @@prevs.include?(@inter)
      @@prevs.shift if @@prevs.length > 4
    end
  end

  class PlayShifted < Flavour
    $q_class2colls[self] = %w[mic]

    attr_accessor :holes_all, :holes_shifted, :holes_unshifted, :shift_by_text, :shift_by_semi

    def self.describe_difficulty
      $num_quiz_replay = { easy: 3, hard: 6 }[$opts[:difficulty]]
      Flavour.difficulty_head +
        ", #{$num_quiz_replay} holes to be shifted by one of #{$std_semi_shifts.length} intervals"
    end
    
    def initialize _first_round
      super _first_round
      choose_shift
    end

    def announce_before
      puts
      puts "\e[0m\e[2mInterval to shift is: \e[0m\e[34m#{@shift_by_text}\e[0m"
      puts
      puts
    end

    def prepare_for_loop to_play, first_round
      choose_shift unless first_round
      to_play.set_all_wanted holes_all
      to_play[:show_in_play] = holes_unshifted
    end

    def mission idx, to_play
      "Play #{@holes_unshifted.join(' ')}, " +
        "shift by #{@shift_by_semi}st to #{@holes_shifted[0]}... ; " +
        "\e[32m#{idx + 1}\e[0m of #{to_play[:all_wanted].length}"
    end
    
    def write_hist to_play
      Util::write_history('play-shifted', 'random-shifted', to_play[:all_wanted])
    end
    
    def hint_in_view
      choices2desc = { '.help-print-unshifted' => 'Solve: Print unshifted sequence, but keep current question',
                       ',solve-print-shifted' => 'Solve: Print shifted sequence, but keep current question',
                       '.help-play-unshifted' => "Play unshifted sequence; similar to '.'",
                       '.help-play-both' => 'Play unshifted sequence first and then shifted, so that you may replay it' }
      answer = Choose::choose_interactive($resources[:quiz_hints] % $quiz_flavour,
                                          choices2desc.keys + [$resources[:just_type_one]]) {|tag| choices2desc[tag]}
      Interact::clear_area_comment
      Interact::clear_area_message
      $ctl_kb_queue.clear
      case answer
      when '.help-print-unshifted'
        puts "\e[#{$lines[:comment_tall]}H"
        puts "\e[0mHelp: unshifted sequence is:\n\n\n"
        puts "\e[32m  #{@holes_unshifted.join('  ')}"
        puts "\n\n\e[0m\e[2m#{$resources[:any_key]}"
        $ctl_kb_queue.deq
        $msgbuf.print 'Help, unshifted:   ' + @holes_unshifted.join('  '), 6, 8, :quiz_solution
      when ',solve-print-shifted'
        puts "\e[#{$lines[:comment_tall]}H"
        puts "\e[0m\e[2mUnshifted is:"
        puts "  #{@holes_unshifted.join('  ')}"
        puts "\n\e[0mSolution: shifted sequence is:"
        puts "\e[32m  #{@holes_shifted.join('  ')}"
        puts "\n\e[0m\e[2mShifted by: #{@shift_by_text}"
        puts "\e[0m\e[2m#{$resources[:any_key]}"
        $ctl_kb_queue.deq
        $msgbuf.print 'Solution, shifted:   ' + @holes_shifted.join('  '), 6, 8, :quiz_solution
      when '.help-play-unshifted'
        puts "\e[#{$lines[:comment] + 1}H"
        puts
        print "      \e[32mUnshifted:   "
        ::Players::play_holes_or_notes_and_handle_kb(@holes_unshifted, hide: :help)
        sleep 2
        print "  \e[32mFirst shifted:   "
        ::Players::play_holes_or_notes_and_handle_kb([@holes_shifted[0]], hide: :help)
        sleep 1
      when '.help-play-both'
        puts "\e[#{$lines[:comment] + 1}H"
        puts
        print "  \e[32mUnshifted:   "
        ::Players::play_holes_or_notes_and_handle_kb(@holes_unshifted, hide: :help)
        sleep 2
        print "    \e[32mShifted:   "
        ::Players::play_holes_or_notes_and_handle_kb(@holes_shifted, hide: %i[all help])
        sleep 1
      else
        raise "Internal error: #{answer}" if answer
      end
      print "\e[0m"
      Interact::clear_area_comment
      Interact::clear_area_message
      $ctl_kb_queue.clear
    end
    
    def choose_shift
      begin
        # favour lower holes and allow a hole to appear multiple times
        all_holes = ($harp_holes + Array.new(6, $harp_holes[0..$harp_holes.length / 2])).then {|x| [x, x, x, x]}.flatten
        # favour intervals up to perfect fifth
        all_shifts = ($std_semi_shifts + $std_semi_shifts.select {|s| s.abs <= 7}.then {|x| [x, x, x, x]}).flatten
        
        unshifted = shift = shifted = nil
        400.times do
          unshifted = all_holes.sample($num_quiz_replay)
          semi_span = all_holes.map {|h| $harp[h][:semi]}.minmax
          # mostly avoid holes, that span more than one octave
          redo if semi_span[1] - semi_span[0] > 12 && rand > 0.1
          shift = all_shifts.sample
          shifted = unshifted.map {|h| $harp[h][:shifted_by][shift]}
          break(:found) if shifted.all?
        end == :found or raise('Internal error: too many tries')
        idesc = if shift > 0
                  $intervals[shift][0] + ' UP'
                else
                  $intervals[-shift][0] + ' DOWN'
                end
        
        @holes_unshifted = unshifted
        @shift_by_semi = shift
        @shift_by_text = "%+dst, #{idesc}" % shift
        @holes_shifted = shifted
        @holes_all = unshifted + shifted
      end while @@prevs.include?([@holes_unshifted, @shift_by_semi])
      @@prevs.shift if @@prevs.length > 2
    end

    def peek_into oride_l_message2
      if oride_l_message2
        puts "\e[#{oride_l_message2}H\e[0m"
        puts "\e[0m\e[2mPlay what you have heard,\n\e[0m\e[94mbut shift to start with:\e[34m"
      else
        Interact::clear_area_comment
        print "\e[#{$lines[:comment]}H\e[0m"
        puts "\e[0m\e[2mPlay what you have heard, shifted by #{shift_by_text},\n\e[0m\e[94mand continue with:\e[34m"
      end
      if oride_l_message2
        8.times do  ## make room for font smblock
          sleep 0.04
          puts
        end
        puts "\e[#{oride_l_message2 - 8}H"
      end
      puts
      Text::do_figlet_unwrapped(holes_shifted[0], 'smblock')
      sleep 0.25
      Sound::play_wave(Sound::this_or_equiv("#{$sample_dir}/%s", $harp[holes_shifted[0]][:note], %w[.wav .mp3]))
      sleep 1
      $ctl_kb_queue.clear
      $msgbuf.print "Shift interval is #{shift_by_text}", 2, 4, :quiz_play_shifted
      $msgbuf.print "Shift holes #{holes_unshifted.join(', ')} to start with #{holes_shifted[0]}", 4, 8, :quiz_play_shifted
    end
  end

  class HitFromOff < Flavour
    $q_class2colls[self] = %w[mic]

    attr_accessor :explicit_choices, :hole_to_hit
    @@explicit_choices = []

    def self.describe_difficulty
      if @@explicit_choices.length > 0
        "\e[0m\e[2mdifficulty is: hit one hole from #{@@explicit_choices.length} given as arguments" 
      else
        Flavour.difficulty_head +
          ', hit one hole from hole sets ' +
          ( $opts[:difficulty] == :easy ? 'blow-low and draw-low' : 'blow-full and draw-full' )
      end
    end
    
    def initialize _first_round
      super _first_round
      choose_hole
    end

    def announce_before
      puts
      puts "\e[0m\e[2mHole to hit is: \e[0m\e[34m#{@hole_to_hit}\e[0m"
      puts
      puts
      Text::do_figlet_unwrapped @hole_to_hit, 'smblock'
      sleep 0.5
    end

    def prepare_for_loop to_play, first_round
      choose_hole unless first_round
      to_play.set_all_wanted [hole_to_hit]
      to_play[:show_in_play] = [hole_to_hit]
      
      $ctl_mic[:redraw] = Set[:silent]
    end

    def mission idx, to_play
      "Put down harp and play #{@hole_to_hit}"
    end
    
    def write_hist to_play
      Util::write_history('hit-from-off', 'random-hole', to_play[:all_wanted])
    end
    
    def hint_in_view
      Interact::clear_area_comment
      Interact::clear_area_message
      print "\e[#{$lines[:comment] + 1}H"
      puts "Help: Put down harp and play\n\n\e[32m   #{@hole_to_hit}\e[0m\n\non the spot and as clean as possible"
      $ctl_kb_queue.clear
      puts "\n\e[0m\e[2m#{$resources[:any_key]}"
      $ctl_kb_queue.clear
      $ctl_kb_queue.deq
      Interact::clear_area_comment
      Interact::clear_area_message
    end
    
    def choose_hole
      begin
        choices = if @@explicit_choices.length > 0
                    @@explicit_choices
                  else
                    hole_set = if $opts[:difficulty] == :easy
                                 %w[blow-low draw-low].sample
                               else
                                 %w[blow-full draw-full].sample
                               end
                    $named_hole_sets[hole_set]
                  end
        @hole_to_hit = choices.sample
        # make sure that @@prevs.length <= num_choices - 1
        @@prevs.shift if @@prevs.length > [2, choices.length - 1].min
      end while @@prevs.include?(@hole_to_hit)
      $testing_custom_array << @hole_to_hit if $testing
    end
  end

  class HearScale < Flavour
    $q_class2colls[self] = %w[scales no-mic]

    def initialize first_round
      super

      @choices = $all_quiz_scales[$opts[:difficulty]].clone
      @choices_orig = @choices.clone

      begin
        @solution = @choices.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2

      @sorted, = Cfg::read_and_parse_scale(@solution, $harp)
      @holes = @sorted.clone.shuffle
      @holes_orig = @holes.clone

      @prompt = 'Choose the scale you have heard:'
      @help_head = 'Scale'
      @scale2holes = @choices.map do |scale|
        holes, = Cfg::read_and_parse_scale(scale, $harp)
        [scale, holes]
      end.to_h
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking one scale out of #{$all_quiz_scales[$opts[:difficulty]].length}"
    end

    def after_solve
      puts
      puts "Playing original scale #{@solution}:"
      sleep 0.5
      play_hons hons: @sorted
      sleep 1
      puts
      puts
      puts "Repeating and showing the question, shuffled scale #{@solution}:"
      sleep 0.5
      play_hons
    end

    def issue_question
      puts "\e[34mPlaying a scale\e[0m\e[2m with \e[0m\e[34m#{@holes.length}\e[0m\e[2m holes\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      play_hons hide: :all
    end

    def tag_desc tag
      $scale2desc[tag] || tag
    end

    def recharge
      super

      @holes = @holes_orig.clone
    end

    def help2
      puts 'Playing sorted holes for scale:'
      play_hons(hons: @sorted, hide: :all)
    end

    def help2_desc
      ['.help-play-ascending', 'Play holes in ascending order']
    end

    def help3
      ModeQuiz::choose_and_play_answer_scale
    end

    def help3_desc
      ['.help-play-compare', 'Select a scale and play it for comparison']
    end
  end

  class MatchScale < Flavour
    $q_class2colls[self] = %w[scales no-mic]

    def initialize first_round
      super

      scales = $all_quiz_scales[$opts[:difficulty]]
      @choices = scales.clone
      @choices_orig = @choices.clone
      @state = Hash.new
      @state[:hide_holes] = :all
      @state_orig = @state.clone
      @scale2holes = scales.map do |scale|
        holes, = Cfg::read_and_parse_scale(scale, $harp)
        [scale, holes]
      end.to_h
      # General goal: for every scale try to find a sequence of holes,
      # that has this scale as its shortest superset. Later we pick one
      # of the scales with equal probability
      pool = Hash.new
      others = Hash.new
      unique = Hash.new
      # having duplicates in all_holes emperically has a higher chance
      # for finding examples even for exotic scales. In addition, this
      # algorithm gives nicer, up-and-down sequences
      all_holes = @scale2holes.values.flatten
      rounds = 0
      # loop until: we have a sequence for every scale and
      until ( pool.keys.length == scales.length &&
              # all scales are the only superset of their sequences or
              pool.values.map {|v| v[1]}.uniq == ['single'] ) ||
            # we have tried often enough
            rounds > 1000
        rounds += 1
        # random length of sequence
        holes = all_holes.sample(6 + rand(5).to_i)
        superset_scales = scales.
                          # must be superset, i.e. contain all holes;
                          # subtracting arrays does work, even if
                          # holes has duplicates (which it has)
                          select {|sc| (holes - @scale2holes[sc]).length == 0}.
                          # group by length, so that we know, if two
                          # or more scales with the same length are
                          # superset; we do not want this, because it
                          # would be ambigous. The result of group_by.to_a
                          # has this form (e.g.):
                          # [[len1,[sc1,sc2]],[len2,[sc3]]]
                          group_by {|sc| @scale2holes[sc].length}.to_a.
                          # sort by length, so that the shortest scale
                          # comes first
                          sort {|g1, g2| g1[0] <=> g2[0]}
        # if there are any matching scales, take shortest but only if it
        # is not ambigous
        next unless superset_scales.length > 0 && superset_scales[0][1].length == 1

        scale = superset_scales[0][1][0]
        # do not overwrite a single match
        next unless !pool[scale] || others[scale]

        pool[scale] = holes
        os = superset_scales.map {|ssc| ssc[1]}.flatten.uniq - [scale]
        others[scale] = ( os.length > 0 ? os : nil )
        unique[scale] = holes -
                        @scale2holes.keys.select {|s| s != scale}
                                    .map {|s| @scale2holes[s]}.flatten
        unique[scale] = nil if unique[scale].length == 0
        ( ierr = if unique[scale] && (unique[scale] - @scale2holes[scale]).length > 0
                   "unique holes #{unique[scale]} not all in chosen scale"
                 elsif others[scale] && unique[scale]
                   'other scales and unique holes at once'
                 end ) &&
          err("Internal error:\n  scale = #{scale}\n  holes = #{holes}\n  scale2holes = #{@scale2holes}\n\n#{ierr}")
      end
      begin
        @solution = pool.keys.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2
      @holes = pool[@solution]
      @others = others[@solution]
      @unique = unique[@solution]
      @holes_scale = @scale2holes[@solution]
      @prompt = "Choose the #{@others ? 'SHORTEST' : 'single'} scale, that contains all the holes:"
      @help_head = 'Scale'
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$all_quiz_scales[$opts[:difficulty]].length} scales out of #{$all_scales.length}"
    end

    def after_solve
      puts
      puts "Playing #{@others ? 'shortest' : 'single'} solution scale #{@solution}:"
      sleep 0.2
      play_hons hons: @holes_scale
      sleep 0.5
      puts
      @state[:hide_holes] = nil
      help3
      puts
      sleep 0.5
      puts 'Playing the holes in question:'
      sleep 0.2
      play_hons
      puts "\n\e[2m"
      if @others
        puts "The other, but longer scales are:  #{@others.join(', ')}"
      elsif @unique
        puts "These holes make this sequence a\nunique fit for scale #{@solution} only:  #{@unique.join(', ')}"
      else
        puts "The sequence shares all its holes with two or more scales,\nbut only with #{@solution} it shares them all."
      end
      puts "\nChoice of scale was among:   #{@choices_orig.join('  ')}"
      puts "\e[0m"
      sleep 0.2
    end

    def issue_question
      puts "\e[34mPlaying #{@holes.length} holes\e[0m\e[2m, which are a subset of #{@others ? 'MULTIPLE scales at once' : 'a SINGLE scale'}\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      play_hons hide: @state[:hide_holes]
    end

    def tag_desc tag
      holes = @scale2holes[tag]
      return nil unless holes

      "#{$scale2desc[tag] || tag} (#{holes.length} holes)"
    end

    def help2
      ModeQuiz::choose_and_play_answer_scale
    end

    def help2_desc
      ['.help-play-compare', 'Select a scale and play it for comparison']
    end

    def help3
      puts 'Playing unique holes of sequence sorted by pitch:'
      play_hons hide: @state[:hide_holes],
                hons: @holes.sort {|a, b| $harp[a][:semi] <=> $harp[b][:semi]}.uniq
    end

    def help3_desc
      ['.help-play-ascending', 'Play holes-in-question in ascending order']
    end

    def help4
      puts 'Showing all holes played (this question only):'
      @state[:hide_holes] = nil
      play_hons hide: [@state[:hide_holes], :help]
    end

    def help4_desc
      ['.help-show-holes', 'Show the holes played']
    end

    def help5
      puts 'Printing all scales with their holes:'
      puts
      maxl = @scale2holes.keys.max_by(&:length).length
      @scale2holes.each do |k, v|
        puts "   \e[2m#{k.rjust(maxl)}:\e[0m\e[32m   #{v.join('  ')}\e[0m"
      end
      puts "\n\e[2m#{@choices.length} scales\n\n"
      puts "\e[2mAnd the holes in question:\e[0m\e[32m   #{@holes.join('  ')}\e[0m"
    end

    def help5_desc
      ['.help-print-scales', 'print all the hole-content of all possible scales']
    end

    def help6
      puts "Printing other scales (if any):\n\e[2m(ie. scales that contain the holes, but are not the shortest)\e[0m"
      puts
      if @others
        puts "\e[32m  " + @others.join('   ') + "\e[0m"
      else
        puts "No other scales!   \e[2mThe scale in question is the only one,\nthat contains all the holes.\e[0m"
      end
      puts
    end

    def help6_desc
      ['.help-other', 'print other scales (if any)']
    end
  end

  class HearInter < Flavour
    $q_class2colls[self] = %w[inters no-mic]

    def initialize first_round
      super

      @choices = $intervals_quiz[$opts[:difficulty]].map {|i| $intervals[i][0]}
      @choices_orig = @choices.clone
      @inter2semi = $intervals.to_a.map {[_2[0], _1]}.to_h

      begin
        inter = ModeQuiz::get_random_interval_as_holes_etc
        @holes = inter[0..1]
        @dsemi = inter[2]
        @solution = inter[3]
      end while @@prevs.include?(@holes) || @dsemi == 0
      @@prevs << @holes
      @@prevs.shift if @@prevs.length > 2

      @prompt = 'Choose the Interval you have heard:'
      @help_head = 'Interval'
    end

    def self.describe_difficulty
      AddInter.describe_difficulty
    end

    def after_solve
      after_solve_interval
    end

    def issue_question
      puts "\e[34mPlaying an interval\e[0m\e[2m to ask for its name\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      sleep 0.1
      play_hons hide: %i[help all]
    end

    def tag_desc tag
      "#{tag} (#{@inter2semi[tag]} st)"
    end

    def help2
      puts 'Playing interval reversed:'
      play_hons reverse: true, hide: :all
    end

    def help2_desc
      ['.help-reverse', 'Play interval reversed']
    end

    def help3
      puts 'Playing all intervals:'
      puts "\e[2mPlease note, that some notes may not be available as holes.\e[0m"
      puts
      maxlen = @inter2semi.keys.map(&:length).max
      @choices_orig.each do |inter|
        sleep 0.5
        note_inter = Theory::semi2note($harp[@holes[0]][:semi] + @inter2semi[inter] * (@dsemi <=> 0))
        print "  \e[32m%-#{maxlen}s\e[0m\e[2m   \e[0m" % inter
        play_hons hons: [@holes[0], note_inter], hide: :all, newline: false
      end
      sleep 0.5
    end

    def help3_desc
      ['.help-play-all', 'Play all intervals over first note']
    end

    def help4
      semis = @holes.map {|h| $harp[h][:semi]}
      if semis.min - 12 >= $min_semi
        semis.map! {|s| s - 12 }
        desc = 'lower'
      else
        semis.map! {|s| s + 12 }
        desc = 'higher'
      end

      puts "Playing interval one octave #{desc}:"
      puts "\e[2mPlease note, that some notes may not be available as holes.\e[0m"
      puts
      play_hons hons: semis.map {|s| Theory::semi2note(s)}, hide: :all
    end

    def help4_desc
      ['.help-move-octave', 'Play interval one octave lower or higher']
    end

    def help5
      ModeQuiz::print_intervals_etc
    end

    def help5_desc
      ['.help-all-inter-songs', 'Solve: Show list of all intervals, semitones and mnemonic songs']
    end

    def help6
      puts 'One of the mnemonic songs (upward) for this interval is:'
      puts
      puts "  \e[94m" + $quiz_interval2song[@dsemi.abs].sample + "\e[0m"
      puts
    end

    def help6_desc
      ['.help-inter-song', 'Name the specific mnemonic song associated with this interval']
    end

    def help7
      choices = { 'Up' => 'one Octave UP',
                  'UpUp' => 'two Octaves UP',
                  'Down' => 'one Octave DOWN',
                  'DownDown' => 'two Octaves DOWN' }
      Choose::prepare_for
      ud = Choose::choose_interactive('About to play the interval shifted by one or two octaves; please choose ', choices.keys) do |ud|
        'Shift ' + choices[ud]
      end
      Choose::clean_up
      if ud
        num_oct = ( choices[ud].split[0] == 'one' ? 1 : 2 )
        direction = ( choices[ud].split[-1] == 'UP' ? +1 : -1 )
        puts "\nPlaying shifted by #{choices[ud]}:\n"
        hshifted = @holes.map do |h|
          semi = Theory::note2semi($hole2note[h]) + direction * num_oct * 8
          if semi > 26 || semi < -28
            puts "\nShifting hole #{h} results in unplayable semitone #{semi}:  TOO " +
                 (semi > 0 ? 'HIGH' : 'LOW') + "\n\n"
            return
          end
          Theory::semi2note(semi)
        end
        play_hons hons: hshifted, hide: :all
      else
        puts "\nNo selection.\n\n"
      end
    end

    def help7_desc
      ['.help-play-shifted', 'Play the interval shifted by one or two octaves up or down']
    end
  end

  class HearChord < Flavour
    $q_class2colls[self] = %w[no-mic]

    def get_variations chord
      $chords_quiz[:hard][chord].map do |var|
        var.map do |sm|
          sm - Theory::note2semi('a4') + Theory::note2semi(@base)
        end
      end
    end

    def initialize first_round
      super

      @choices = $chords_quiz[$opts[:difficulty]].keys
      @choices_orig = @choices.clone
      @base = $key + '4'
      @key_contributes_to_solution = :broader_coverage

      begin
        @solution = @choices.sample
        @variations = get_variations @solution
        @semis = if $opts[:difficulty] == :hard
                   @variations.sample
                 else
                   @variations[0]
                 end
      end while @@prevs.include?(@semis)
      @@prevs << @semis

      @@prevs.shift if @@prevs.length > 2

      @prompt = 'Choose the Chord you have heard:'
      @help_head = 'Chord'
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$chords_quiz[$opts[:difficulty]].length} " +
        ($opts[:difficulty] == :hard ? "chords with a total of #{$chords_quiz[$opts[:difficulty]].values.flatten(1).length} variations" : 'simple chords')
    end

    def play_base_note
      print "Base note:  #{@base}"
      wfile = Sound::this_or_equiv("#{$sample_dir}/%s", @base, %w[.wav .mp3])
      cmd = if $testing
              'sleep 1'
            else
              "play -q --norm=#{$vol.to_i} #{wfile} trim 0 1"
            end
      Util::sys cmd, $sox_fail_however
    end

    def play_chord gap: 0, dura: 1, semis: @semis
      tfiles = Sound::synth_for_inter_or_chord(semis, gap, dura, 'pluck')
      cmd = if $testing
              'sleep 1'
            else
              "play -q --norm=#{$vol.to_i} --combine mix " + tfiles.join(' ')
            end
      Util::sys cmd, $sox_fail_however
    end

    def after_solve
      puts
      play_base_note
      puts "\nChord as single notes:"
      tfiles = Sound::synth_for_inter_or_chord(@semis, 0, 0.7, 'pluck')
      @semis.zip(tfiles).each do |s, w|
        print '  ' + Theory::semi2note(s)
        cmd = if $testing
                'sleep 1'
              else
                "play -q --norm=#{$vol.to_i} " + w
              end
        Util::sys cmd, $sox_fail_however
      end
      puts
      puts "\nChord as a whole:\n  " + @semis.map {|s| Theory::semi2note(s)}.join('  ')
      play_chord
    end

    def issue_question
      puts "\e[94mKey of #{$key.upcase}\e[34m: Playing the base note #{@base} and then an unknown chord to ask for its name\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      sleep 0.1
      puts
      play_base_note
      puts
      sleep 0.1
      print 'Chord in question: '
      3.times do
        print ' ?'
        play_chord
      end
      puts
    end

    def help2
      puts
      play_base_note
      puts
      print 'Playing chord with gaps: '
      play_chord gap: 0.2, dura: 3
      puts '?'
    end

    def help2_desc
      ['.help-gapped', 'Play chord with gaps']
    end

    def plpr_vars show: false, vars: @variations, head: true
      if head
        if vars.length == 1
          puts 'For this chord and difficulty there is only one variation. Playing it:'
        else
          puts "Playing #{vars.length} variations of chord (3 times each),\nwhere 1 of them is already known:"
        end
        puts
      end
      vars.each_with_index do |var, idx|
        sleep 0.5 if idx > 0
        print '  '
        play_base_note
        puts
        print "Variation #{idx + 1}:"
        if show
          print "  \e[32m"
          print var.map {|s| Theory::semi2note(s)}.join('  ')
          print "\e[0m  "
        else
          print '  ?'
        end
        3.times {play_chord semis: var}
        puts
      end
    end

    def help3
      plpr_vars show: false
    end

    def help3_desc
      return unless $opts[:difficulty] == :hard

      ['.help-play-vars', 'Play all variations of chord']
    end

    def help4
      plpr_vars show: true
    end

    def help4_desc
      return unless $opts[:difficulty] == :hard

      ['.help-play-print-vars', 'Play and print all variations of chord']
    end

    def help5
      puts 'Playing all chords%s, 3 times each:' %
           ($opts[:difficulty] == :hard ? ' (one variation only)' : '')
      puts
      @choices_orig.each do |chord|
        play_base_note
        puts
        print "\e[32mChord #{chord}\e[0m "
        semis = if chord == @solution
                  @semis
                else
                  get_variations(chord)[0]
                end
        3.times do
          print '.'
          play_chord semis: semis
        end
        puts
      end
    end

    def help5_desc
      if $opts[:difficulty] == :hard
        ['.help-play-all-chords', 'Play all chords one variation each']
      else
        ['.help-play-all-chords', 'Play all chords']
      end
    end

    def help6
      puts 'Playing all chords with all variations, 3 times each:'
      @choices_orig.each do |chord|
        puts "\e[32mChord #{chord}\e[0m"
        plpr_vars vars: get_variations(chord), head: false
      end
    end

    def help6_desc
      return unless $opts[:difficulty] == :hard

      ['.help-play-all-chords-vars', 'Play all chords with all variations']
    end

    def help7
      puts "Printing chord (base #{$key}4),"
      print '                as notes:  '
      puts @semis.map {|s| Theory::semi2note(s)}.join('  ')
      print '  diff semitones to base:  '
      semi_base = Theory::note2semi($key + '4')
      puts @semis.map {|s| (s - semi_base).to_s}.join('  ')
    end

    def help7_desc
      ['.help-print', 'Print notes and semitones of chord']
    end
  end

  class AddInter < Flavour
    $q_class2colls[self] = %w[silent inters no-mic]

    def initialize first_round
      super

      begin
        inter = ModeQuiz::get_random_interval_as_holes_etc
        @holes = inter[0..1]
        @dsemi = inter[2]
        @verb = inter[2] > 0 ? 'add' : 'subtract'
        @solution = [@holes[1], $harp[@holes[1]][:equiv]].flatten.uniq
      end while @@prevs.include?(@holes)
      @@prevs << @holes
      @@prevs.shift if @@prevs.length > 2

      @choices = []
      $intervals_quiz[$opts[:difficulty]].each do |inter|
        [inter, -inter].each do |int|
          @choices << $semi2hole[$harp[@holes[0]][:semi] + int]
        end
      end
      @choices.compact!
      @choices_orig = @choices.clone

      @prompt = "Enter the result of #{@verb}ing hole #{@holes[0]} and interval #{$intervals[@dsemi.abs][0]}:"
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$intervals_quiz[$opts[:difficulty]].length} intervals out of #{$intervals.length}"
    end

    def after_solve
      after_solve_interval
    end

    def issue_question
      puts "\e[34mTake hole \e[94m#{@holes[0]}\e[34m and #{@verb} interval '\e[94m#{$intervals[@dsemi.abs][0]}\e[34m'\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      puts 'Playing interval:'
      play_hons hide: @holes[1]
    end

    def help2_desc
      ['.help-play-inter', 'Play interval']
    end

    def help3
      ModeQuiz::print_intervals_etc
    end

    def help3_desc
      ['.help-show-all-intervals', 'Show list of all intervals, semitones and mnemonic songs']
    end

    def help4
      puts 'Show holes as notes:'
      print_chart_holes_as_notes
    end

    def help4_desc
      ['.help-chart-notes', 'Show solution in chart with notes']
    end

    def help5
      puts 'Show holes as semitones:'
      print_chart_holes_as_semitones
    end

    def help5_desc
      ['.help-chart-semis', 'Show solution in chart with holes as semitones']
    end
  end

  class InterSong < Flavour
    $q_class2colls[self] = %w[silent inters no-mic]

    def initialize first_round
      super

      @interval2song = $intervals_quiz[$opts[:difficulty]]
                       .select {|i| i > 0}
                       .map {|inter| [inter, $quiz_interval2song[inter].sample]}.to_h

      @qdesc, @adesc, qi2ai = if rand > 0.5
                                ['interval', 'song', @interval2song]
                              else
                                ['song', 'interval', @interval2song.invert]
                              end

      @choices = qi2ai.values

      begin
        @qitem = qi2ai.keys.sample
      end while @@prevs.include?(@qitem)
      @@prevs << @qitem
      @@prevs.shift if @@prevs.length > 2

      @solution = qi2ai[@qitem]
      @base_semi = Theory::note2semi($key + '4')
      if @qdesc == 'interval'
        @inter_semi = @qitem
        @song = @solution
      else
        @inter_semi = qi2ai[@qitem]
        @choices.map! {|c| Theory::describe_inter_semis(c)}
        @solution = Theory::describe_inter_semis(@solution)
        @song = @qitem
      end
      @choices_orig = @choices.clone

      @prompt = "Matching #{@adesc}:"
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$intervals_quiz[$opts[:difficulty]].length} intervals out of #{$quiz_interval2song.length}"
    end

    def after_solve
      puts
      puts "Playing interval \e[32m#{Theory::describe_inter_semis(@inter_semi)}\e[0m starting at #{Theory::semi2note(@base_semi)};\nthis is the same interval as in song '#{@song}':"
      play_hons hons: [Theory::semi2note(@base_semi), Theory::semi2note(@base_semi + @inter_semi)]
    end

    def issue_question
      if @qdesc == 'interval'
        puts "\e[34mGiven the interval of \e[94m#{Theory::describe_inter_semis(@qitem)}\e[34m, name the song, that starts with this interval\e[0m"
      else
        puts "\e[34mGiven the song '\e[94m#{@qitem}\e[34m', name the the interval,\nthat this song starts with\e[0m"
      end
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      puts 'Playing interval:'
      puts
      if @qdesc == 'interval'
        print "   \e[32m#{Theory::describe_inter_semis(@inter_semi)}\e[0m:  "
      else
        print "   \e[32m#{@qitem}\e[0m:  "
      end
      play_hons hons: [Theory::semi2note(@base_semi), Theory::semi2note(@base_semi + @inter_semi)], newline: false
    end

    def help2_desc
      ['.help-play-inter', 'Play interval']
    end

    def help3
      puts 'Playing all intervals:'
      puts
      @interval2song.each do |inter, song|
        if @qdesc == 'interval'
          print "   \e[32m#{Theory::describe_inter_semis(inter)}\e[0m:  "
        else
          print "   \e[32m#{song}\e[0m:  "
        end
        play_hons hons: [Theory::semi2note(@base_semi), Theory::semi2note(@base_semi + inter)], newline: false
      end
    end

    def help3_desc
      ['.help-play-all-inters', 'Play all intervals']
    end

    def help4
      puts 'All pairs of intervals and songs:'
      puts
      @interval2song.each do |inter, song|
        puts "   \e[2mInterval: \e[0m#{Theory::describe_inter_semis(inter)}"
        puts "       \e[2mSong: \e[0m\e[32m#{song}\e[0m"
        puts
      end
    end

    def help4_desc
      ['.help-print-all-inters', 'Print all intervals along with their mnemonic song']
    end
  end

  class TellInter < Flavour
    $q_class2colls[self] = %w[silent inters no-mic]

    def initialize first_round
      super

      begin
        inter = ModeQuiz::get_random_interval_as_holes_etc sorted: true
        @holes = inter[0..1]
        @dsemi = inter[2]
        @solution = inter[3]
      end while @@prevs.include?(@holes)
      @@prevs << @holes
      @@prevs.shift if @@prevs.length > 2

      @choices = $intervals_quiz[$opts[:difficulty]].map {|st| $intervals[st][0]}
      @choices_orig = @choices.clone

      @prompt = "Enter the interval between holes #{@holes[0]} and #{@holes[1]}:"
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$intervals_quiz[$opts[:difficulty]].length} intervals out of #{$intervals.length}"
    end

    def after_solve
      after_solve_interval
    end

    def issue_question
      puts
      puts "\e[34mAsking for the interval between holes \e[94m#{@holes[0]}\e[34m and \e[94m#{@holes[1]}\e[0m\e[2m\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      puts 'Playing interval:'
      play_hons
      [['lower', -12], ['higher', +12]].each do |text, dsemi|
        sleep 0.5
        puts "\nOne octave #{text}:"
        play_hons hons: @holes.map {|h| Theory::semi2note($harp[h][:semi] + dsemi)}, hide: :all
      end
    end

    def help2_desc
      ['.help-play-inter', 'Play interval']
    end

    def help3
      puts 'Show holes as notes:'
      print_chart_holes_as_notes
    end

    def help3_desc
      ['.help-chart-notes', 'Show chart with notes']
    end

    def help4
      puts 'Show holes as semitones:'
      print_chart_holes_as_semitones
    end

    def help4_desc
      ['.help-chart-semis', 'Show chart with holes as semitones']
    end

    def help5
      puts 'One of the mnemonic songs (upward) for this interval is:'
      puts
      puts "  \e[94m" + $quiz_interval2song[@dsemi.abs].sample + "\e[0m"
      puts
    end

    def help5_desc
      ['.help-inter-song', 'Name the mnemonic song associated with this interval']
    end
  end

  class PlayersDetails < Flavour
    $q_class2colls[self] = %w[silent no-mic]

    def initialize first_round
      super

      $players ||= FamousPlayers.new
      @pitems = %w[bio notes songs].shuffle
      @qitem = @pitems.sample
      @hitems = @pitems.clone
      @hitems.rotate!(@hitems.find_index(@qitem))

      begin
        @solution = $players.structured.keys.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2

      # take 8 players to choose from
      @choices = (($players.structured.keys - [@solution]).sample(7) + [@solution]).shuffle
      @@choices = @choices_orig = @choices.clone

      @structured = $players.structured[@solution]
      @prompt = 'Enter the name of the player described above:'
    end

    def self.describe_difficulty
      "One of #{@@choices.length} of players (chosen at random from a total of #{$players.structured.length})"
    end

    def after_solve
      puts
      ModePrint::print_player $players.structured[@solution]
    end

    def issue_question
      puts
      puts "\e[34mAsking for the name of the player with  \e[94m#{@qitem.upcase}\e[34m  given below\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      puts
      puts "\e[32m#{@qitem.capitalize}:\e[0m"
      @structured[@qitem].each {|l| puts '  ' + l}
    end

    def help2
      @hitems.rotate!
      puts "\e[32m#{@hitems[0].capitalize}:\e[0m"
      @structured[@hitems[0]].each {|l| puts '  ' + l}
      puts
      puts "\e[2m(invoke again for even more information)\e[0m"
    end

    def help2_desc
      ['.help-more-info', 'Show additional information about player']
    end
  end

  class PlayersPictures < Flavour
    $q_class2colls[self] = %w[silent no-mic]

    def initialize first_round
      super

      $players ||= FamousPlayers.new

      @players_w_images = $players.structured.keys.select {|nm| $players.structured[nm]['image']}
      begin
        @solution = @players_w_images.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2

      # take 8 players to choose from
      @choices = (($players.structured.keys - [@solution]).sample(7) + [@solution]).shuffle
      @@choices = @choices_orig = @choices.clone

      @structured = $players.structured[@solution]
      @prompt = 'Enter the name of the player shown above:'

      wdth = $term_width - 4
      hght = $conf[:chafa_does_ascii] ? $term_height - 2 : ($term_height / 2 - 2).to_i
      @chafa_args = $conf[:chafa_default_args] + "--size #{wdth}x#{hght} --view-size #{wdth}x#{hght} --align center"
      

    end

    def self.describe_difficulty
      "One of #{@@choices.length} of players (chosen at random from a total of #{@players_w_images.length} with images)"
    end

    def after_solve
      puts
      ModePrint::print_player $players.structured[@solution]
    end

    def issue_question
      # This code makes room for picture and repositions the cursor;
      # it has proven to be necessary for KDE Konsole but is not
      # needed for Windows Terminal
      sleep 0.05
      $term_height.times do |i|
        puts ' ' # Otherwise Windows-Terminal shows no scrolling behaviour (?)
        sleep 0.01 if i % 2 == 0
      end
      puts "\e[H"
      puts
      puts
      print Util::sys("chafa #{@chafa_args} #{$players.structured[@solution]['image']}")
    end
  end

  class KeyHarpSong < Flavour
    $q_class2colls[self] = %w[silent no-mic layout]

    def initialize first_round
      super

      harp2song = ModeQuiz::get_harp2song(basic_set: $opts[:difficulty] == :easy)

      @qdesc, @adesc, qi2ai = if rand > 0.5
                                ['harp', 'song', harp2song]
                              else
                                ['song', 'harp', harp2song.invert]
                              end
      @choices = qi2ai.values
      @choices_orig = @choices.clone

      begin
        @qitem = qi2ai.keys.sample
      end while @@prevs.include?(@qitem)
      @@prevs << @qitem
      @@prevs.shift if @@prevs.length > 2

      @solution = qi2ai[@qitem]

      @prompt = "Key of #{@adesc}:"
      @help_head = "#{@adesc} with key of".capitalize
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$opts[:difficulty] == :easy ? 4 : 12} keys out of 12"
    end

    def issue_question
      puts "\e[34mGiven a  \e[94m#{@qdesc.upcase}\e[34m  with key of '\e[94m#{@qitem}\e[34m', name the matching key for the  \e[94m#{@adesc}\e[0m\e[2m\n(2nd position)\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      note = Theory::semi2note(ModeQuiz::key2semi(@solution.downcase))
      puts "Playing note (octave #{note[-1]}) for answer-key of #{@adesc}:"
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      puts
      ::Players::play_holes_or_notes_and_handle_kb [note], hide: [note, :help]
      Interact::make_term_cooked
    end

    def help2_desc
      ['.help-play-answer', "Play note for answer-key of #{@adesc}"]
    end
  end

  class HoleNote < Flavour
    $q_class2colls[self] = %w[silent no-mic layout]

    def initialize first_round
      super

      @samples_needed = false
      @key_contributes_to_solution = :broader_coverage

      @hole_set = if $opts[:difficulty] == :hard
                    nil
                  else
                    $named_hole_sets.keys.sample
                  end

      @holes = if @hole_set
                 $named_hole_sets[@hole_set]
               else
                 $harp_holes
               end

      hole2note = @holes.map {|h| [h, $harp[h][:note].gsub(/\d+/, '')]}.to_h
      note2hole = hole2note.each_with_object(Hash.new {|h, k| h[k] = Array.new}) do |hn, memo|
        memo[hn[1]] << hn[0]
      end

      @a_is_hole = @q_is_note = ( rand > 0.5 )
      @qdesc, @adesc, qi2ai = if @a_is_hole
                                ['note', 'hole', note2hole]
                              else
                                ['hole', 'note', hole2note]
                              end

      @choices = qi2ai.values
      @choices_orig = @choices.clone

      begin
        @qitem = qi2ai.keys.sample
      end while @@prevs.include?(@qitem)
      @solution = qi2ai[@qitem]
      @@prevs << @qitem
      @@prevs.shift if @@prevs.length > 2

      @note = if @q_is_note
                @qitem
              else
                hole2note[@qitem]
              end

      @any_clause = ( @solution.is_a?(Array) ? "(any of #{@solution.length})" : '(single choice)' )
      @prompt = "#{@adesc.capitalize} #{@any_clause} for #{@qdesc} #{@qitem}:"
      @help_head = "#{@adesc} with key of".capitalize
    end

    def self.describe_difficulty
      Flavour.difficulty_head + ', taking ' +
        if $opts[:difficulty] == :easy
          "only holes from a hole set"
        else
          'all holes of harp'
        end
    end

    def issue_question
      puts "\e[34mGiven the    \e[94m#{@qdesc.upcase}\e[34m   \e[94m#{@qitem}\e[34m   " +
           ( @hole_set ? " (taken from set '#{@hole_set}', with #{$named_hole_sets[@hole_set].length} holes)" : '(taken from all holes of harp)' ) +
           "\nname the matching \e[94m#{@adesc}\e[34m #{@any_clause};    \e[94mKEY of #{$key}\e[34m\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      if @a_is_hole
        puts 'Chart with answer spread:'
        print_chart_notes spread: @note
      else
        puts 'Chart with answer hidden:'
        print_chart_notes hide: @note
      end
    end

    def help2_desc
      ['.help-chart', 'Print chart with context for solution']
    end

    def help3
      print 'The relevant hole set is '
      if @hole_set
        print "'#{@hole_set}'"
      else
        print 'all holes of harp'
      end
      print "; therefore the answer\nis among "

      if @adesc == 'note'
        puts 'the notes from these holes:'
      else
        puts 'these holes:'
      end
      puts
      puts @holes.join('  ')
    end

    def help3_desc
      ['.help-hole-set', 'Print the relevant set of holes']
    end

    def after_solve
      puts
      puts 'Chart with notes:'
      print_chart_notes mark: @note
    end
  end

  class HoleNoteKey < Flavour
    $q_class2colls[self] = %w[silent no-mic layout]

    def initialize first_round
      super

      @samples_needed = false
      @difficulty_to_key_set = { easy: $common_harp_keys, hard: $all_harp_keys }
      @key_contributes_to_solution = :part_of_solution

      @choices = @difficulty_to_key_set[$opts[:difficulty]].clone
      @choices_orig = @choices.clone

      change_key if first_round && !$opts[:keep_key]
      @solution = $key

      @prompt = 'What is the key of harp for the hole-note relations given above:'
      @help_head = "#{@adesc} with key of".capitalize
    end

    def self.describe_difficulty
      Flavour.difficulty_head + ', taking ' +
        if $opts[:difficulty] == :easy
          'common harp keys only'
        else
          'all harp keys'
        end
    end

    def issue_question
      puts "\e[34mGiven the mapping of holes to notes below, name the key of the harp\n\n"
      print_mapping hide_note: $key, no_semis: true
      puts "\e[0m\n"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      puts 'Chart with notes:'
      print_chart_notes
    end

    def help2_desc
      ['.help-chart-notes', 'Print harmonica chart with notes']
    end

    def help3
      print_mapping color: false
    end

    def help3_desc
      ['.help-semis', 'Print semitone-diffs for hole-sets']
    end

    def after_solve
      puts "\nThese are some mappings of holes to notes:\n\n"
      print_mapping color: false
    end
  end

  class HoleHideNote < Flavour
    $q_class2colls[self] = %w[silent no-mic layout]

    def initialize first_round
      super

      @key_contributes_to_solution = :part_of_solution
      change_key if first_round && !$opts[:keep_key]
      @samples_needed = false
      @hs_name = @@hole_sets_names.sample
      @choices = ($named_hole_sets[@hs_name].map {|h| $harp[h][:note].gsub(/\d+$/, '')} - [$key]).uniq
      @choices_orig = @choices.clone
      begin
        @solution = @choices.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2
      @prompt = "Pick the hidden note in the hole-set '#{@hs_name}' given above:"
      @help_head = 'Note'
    end

    def self.describe_difficulty
      Flavour.difficulty_head + ', taking ' +
        if $opts[:difficulty] == :easy
          'common harp keys only'
        else
          'all harp keys'
        end
    end

    def issue_question
      puts "\e[34mGiven the mapping of holes to notes below, pick the hidden note\n\n"
      print_mapping no_semis: true, sets: [@hs_name], hide_note: @solution
      puts "\e[0m\n"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
    end

    def help2
      puts 'Some semitone values for given hole-sets:'
      print_mapping color: false, no_notes: true
    end

    def help2_desc
      ['.help-semis', 'Print semitone-diffs for hole-sets']
    end

    def after_solve
      puts "\nThese are some mappings of holes to notes:\n\n"
      puts "Key is #{$key}"
      puts
      print_mapping color: false
    end
  end

  class HearHoleSet < Flavour
    $q_class2colls[self] = %w[no-mic]

    def initialize first_round
      super

      @difficulty_to_key_set = { easy: $common_harp_keys, hard: $all_harp_keys }
      @key_contributes_to_solution = :part_of_solution
      @harp_keys = @difficulty_to_key_set[$opts[:difficulty]]
      change_key if first_round && !$opts[:keep_key]
      @choices = @harp_keys.map {|chk| @@hole_sets_names.map {|hs| "#{chk}-#{hs}"}}.flatten
      @choices_orig = @choices.clone

      @hole_set = @@hole_sets_names.sample
      @solution = "#{$key}-" + @hole_set.to_s
      @holes = $named_hole_sets[@hole_set]

      @prompt = 'Pick the key and hole-set, that has been played:'
      @help_head = 'key and hole-set'
    end

    def self.describe_difficulty
      Flavour.difficulty_head + ', taking ' +
        if $opts[:difficulty] == :easy
          'common harp keys only'
        else
          'all harp keys'
        end + " and hole sets #{@@hole_sets_names.join(', ')}"
    end

    def issue_question
      puts "\e[34mUsing a key and playing a hole set\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      play_hons hide: :all
    end

    def help2
      maxlen = $named_hole_sets.keys.map(&:length).max
      puts 'Showing all hole sets:'
      $named_hole_sets.each do |name, holes|
        puts "  #{name.to_s.rjust(maxlen)} : " + holes.join('  ')
      end
    end

    def help2_desc
      ['.help-show-all-hole-sets', 'Show all hole sets']
    end

    def help3
      puts "The hole set is   '#{@hole_set}':   #{@holes.join('  ')}"
      @choices.select! {|c| c[@hole_set.to_s]}
    end

    def help3_desc
      ['.help-hole-set', 'Reveal the hole-set']
    end

    def help4
      puts "The key is   '#{$key}'."
      @choices.select! {|c| c.start_with?($key + '-')}
    end

    def help4_desc
      ['.help-key', 'Reveal the key']
    end

    def help5
      puts "Change (via +-RET) the adjustable pitch played until\nit matches the key of the sequence."
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      ::Players::play_interactive_pitch_semi explain: false, start_key: $key, return_accepts: true
      Interact::make_term_cooked
    end

    def help5_desc
      ['.help-pitch', 'Play an adjustable pitch to compare']
    end

    def after_solve
      puts
      puts "Playing key-hole-set #{@solution}:"
      puts
      play_hons
      play_hons hons: @holes.map {|h| $hole2note[h]}
    end
  end

  class HearKey < Flavour
    $q_class2colls[self] = %w[no-mic]

    @@seqs = [[[0, 3, 0, 3, 2, 0, 0], 'st louis'],
              [[0, 3, 0, 3, 0, 0, 0, -1, -5, -1, 0], 'wade in the water'],
              [[0, 4, 0, 7, 10, 12, 0], 'intervals'],
              [[0, 0, 8, 8, 6, 6, 3, 3], 'box'],
              [[0, 0, 0], 'repeated'],
              [[0, 4, 7, -3, 0, 4, 2, 5, 9, -5, -1, 2, 0, 0], 'chord progression'],
              [:chord, 'chord']]

    def initialize first_round
      super

      @difficulty_to_key_set = { easy: $common_harp_keys, hard: $all_harp_keys }
      @key_contributes_to_solution = :part_of_solution

      @@seqs.rotate!(rand(@@seqs.length).to_i)
      @seq = @@seqs[0][0]
      @nick = @@seqs[0][1]
      @compare_key = nil

      harp2song = ModeQuiz::get_harp2song(basic_set: $opts[:difficulty] == :easy)
      @choices = harp2song.keys
      @choices_orig = @choices.clone

      begin
        @solution = @choices.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2
      change_key(key: @solution) unless $opts[:keep_key]

      @prompt = 'Key of sequence that has been played:'
      @help_head = 'Key'
      @wavs_created = nil
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking #{$opts[:difficulty] == :easy ? 4 : 12} keys out of 12"
    end

    def issue_question silent: false
      unless silent
        puts "\e[34mHear the sequence of notes '#{@nick}' and name its key\e[0m"
        puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      end
      isemi = ModeQuiz::key2semi(@solution.downcase)
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      if @seq == :chord
        semis = [0, 4, 7].map {|s| isemi + s}
        @wavs_created ||= Sound::synth_for_inter_or_chord(semis, 0.2, 2, :sawtooth)
        ::Players::play_recording_and_handle_kb @wavs_created
      elsif @seq.is_a?(Array)
        notes = @seq.map {|s| Theory::semi2note(isemi + s)}
        puts
        ::Players::play_holes_or_notes_and_handle_kb notes, hide: [Theory::semi2note(isemi), :help]
      else
        raise "Internal error: #{seq}"
      end
      Interact::make_term_cooked
    end

    def help2
      @@seqs.rotate!
      @seq = @@seqs[0][0]
      @nick = @@seqs[0][1]
      puts "Sequence of notes changed to '#{@nick}'."
      issue_question silent: true
    end

    def help2_desc
      ['.help-other-seq', 'Choose a different sequence of notes']
    end

    def help3
      puts "Change (via +-RET) the adjustable pitch played until\nit matches the key of the sequence."
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      harp2song = ModeQuiz::get_harp2song(basic_set: false)
      song2harp = harp2song.invert
      compare_key_harp = @compare_key && song2harp[@compare_key]
      compare_key_harp = ::Players::play_interactive_pitch_semi explain: false, start_key: compare_key_harp, return_accepts: true
      Interact::make_term_cooked
      @compare_key = harp2song[compare_key_harp]
      puts "\nPlease note, that this key '#{@compare_key}' is not among possible solutions!\n" unless @choices.map(&:downcase).include?(@compare_key)
      puts "\nNow compare key '#{@compare_key}' back to sequence:"
      issue_question silent: true
    end

    def help3_desc
      ['.help-pitch', 'Play an adjustable pitch to compare']
    end

    def help4
      puts 'Playing all possible solutions.'
      notes = @choices.map {|k| Theory::semi2note(ModeQuiz::key2semi(k))}
      play_hons hons: notes
    end

    def help4_desc
      ['.help-play-choices', 'Play each of the choices']
    end

    def after_solve
      puts
      puts "Playing key (of sequence) #{@solution}:"
      sleep 0.1
      puts
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      puts
      ::Players::play_holes_or_notes_and_handle_kb [Theory::semi2note(ModeQuiz::key2semi(@solution))], hide: :help
      Interact::make_term_cooked
    end
  end

  class HearHole < Flavour
    $q_class2colls[self] = %w[no-mic]

    def initialize first_round
      super

      @samples_needed = false
      @hole_set = $named_hole_sets.keys.sample

      @choices = $named_hole_sets[@hole_set]
      @choices_orig = @choices.clone
      begin
        @solution = @choices.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2
      @prompt = "Hole that has been played (hole set '#{@hole_set}', key of #{$key}):"
      @help_head = 'Hole'
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", taking one key out of #{$common_harp_keys.length} keys and one hole-set from #{$named_hole_sets.keys.length}"
    end

    def issue_question silent: false
      unless silent
        puts "\e[34mHear a hole from set '#{@hole_set}' and key #{$key} and name it\e[0m"
        puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      end
      play_hons hide: :all, hons: [@solution]
    end

    def help2
      other = ($named_hole_sets[@hole_set] - [@solution]).sample
      puts "Another hole, but from the same hole set '#{@hole_set}':"
      play_hons hons: [other]
    end

    def help2_desc
      ['.help-other', 'Play and name another hole from the same set']
    end

    def help3
      ($named_hole_sets[@hole_set] - [@solution]).sample
      puts "Playing hole set   #{$named_hole_sets[@hole_set].join('  ')}   but shuffled:"
      @shuffled = $named_hole_sets[@hole_set].shuffle if !@shuffled || @shuffled.length != @choices.length
      play_hons hide: :all, hons: @shuffled
      puts
      puts 'Shuffled set ist kept, so you may repeat.'
    end

    def help3_desc
      ['.help-shuffle', 'Play the hole set, shuffled']
    end

    def after_solve
      puts
      puts "Playing hole #{@solution}, from set '#{@hole_set}', key of #{$key}:"
      sleep 0.1
      puts
      play_hons hons: [@solution]
      puts
    end
  end

  class KeepTempo < Flavour
    $q_class2colls[self] = %w[mic]

    @@explained = false
    @@history = Array.new
    @@grade_names = { 1 => 'excellent!',
                      2 => 'good',
                      3 => 'fair',
                      4 => 'so-so',
                      5 => 'poor' }
    @@grade_colors = { 1 => 92,
                       2 => 92,
                       3 => 93,
                       4 => 93,
                       5 => 91 }

    def self.describe_difficulty
      # implement this for unit-test only
    end

    def initialize _first_round
      super
    end

    def clear_history
      @@history = Array.new
    end

    def set_params
      @bpm = if $opts[:difficulty] == :easy
               60 + 5 * rand(6)
             else
               50 + 5 * rand(10)
             end
      @beats_keep = if $opts[:difficulty] == :easy
                      6 + 2 * rand(4)
                    else
                      10 + 2 * rand(6)
                    end
      @beats_intro = @bpm >= 70 ? 8 : 6
      @beats_outro = 4

      @beats_intro = @beats_keep = @beats_outro = 4 if $testing

      @secs_per_beat = 60.0 / @bpm
      @markers = nil

      @recording = "#{$dirs[:tmp]}/tempo_recording.wav"
      @recording2 = "#{$dirs[:tmp]}/tempo_recording2.wav"
    end

    def issue_question
      puts
      if @@explained
        puts "\e[0mParameters (#{$opts[:difficulty]}):"
        puts "  BPM:             #{@bpm} bpm"
        puts '  PICK-UP-TEMPO:   %2s beats' % @beats_intro.to_s
        puts '  KEEP-TEMPO:      %2s' % @beats_keep.to_s
        puts '  TOGETHER-AGAIN:  %2s' % @beats_outro.to_s
        puts "\n\n"
      else
        puts "\e[34mAbout to play and record the keep-tempo challenge with tempo \e[0m#{@bpm} bpm\e[34m\nand #{@beats_keep} beats to keep (hole '#{$typical_hole}'); #{Flavour.difficulty_head}.\n\e[0m\e[2m\nThese are the steps:\n\n"
        puts " \e[0mPICK-UP-TEMPO:  %2s\e[2m ; Harpwise plays and blinks a stretch of #{@beats_intro} beats\n  and you are invited to join with the same tempo and hole '#{$typical_hole}'" % @beats_intro.to_s
        puts " \e[0mKEEP-TEMPO:     %2s\e[2m ; Playing pauses for #{@beats_keep} beats, but you should\n  continue on your own; this will be recorded for later analysis" % @beats_keep
        puts " \e[0mTOGETHER-AGAIN: %2s\e[2m ; The wise blinks again (but does not play) for\n  #{@beats_outro} beats and in time with the initial stretch, so that you can hear,\n  if you are still on the beat; recording goes on" % @beats_outro
        puts " \e[0mANALYSIS\e[2m + HISTORY:\e[2m The recording will be analysed and the result\n  displayed. If you repeat the same set of params multiple times,\n  their historical course is shown"
        puts "\n(and then repeat with same or with changed params)\n\n"
        @@explained = true
      end
    end

    def play_and_record
      # generate needed sounds
      frac_sound = 0.3
      intro, = ModeQuiz::quiz_generate_tempo('t', @bpm, @beats_intro, frac_sound)
      FileUtils.cp($test_wav, @recording2) if $testing

      puts "\e[2K\r\e[0mReady to play?\n\nThen press any key and start to play in sync ..."
      puts "\e[2mOr press TAB or BACKSPACE to get another set of parameters\e[0m"
      print "\e[?25l"  ## hide cursor
      char = Interact::one_char
      return false if %w[TAB BACKSPACE].include?(char)

      puts
      print "\e[?25l"
      puts
      puts "\e[0m#{@bpm} BPM,  #{@beats_intro} + #{@beats_keep} + #{@beats_outro} = #{@beats_intro + @beats_keep + @beats_outro} beats\e[2m;  no help or pause, while playing this.\e[0m\n\n"

      # Do some animation for making room
      (1..20).each do |n|
        puts "\e[0m\e[34m " + (n == 1 ? '....and....' : '...........')
        sleep 0.025
      end
      20.times do
        print "\e[A\r\e[K"
        sleep 0.025
      end

      puts "\r\e[0m\e[2mPlay and record:"
      puts "\e[2m----------------"

      # Play sound and show markers
      wait_thr = Thread.new do
        cmd_play = if $testing
                     'sleep 5'
                   else
                     "play --norm=#{$vol.to_i} -q #{intro}"
                   end
        play_pid = Process.spawn cmd_play
        Process.wait(play_pid)
        err("sound process had problems: #{$?}") if $?.exitstatus != 0
      end
      ts_play_start = Time.now.to_f

      # General rules: wait for intro and show beat-markers; make timing decisions based on
      # current time and appropriate start-time to compensate for variations in timing of
      # code-execution

      puts
      puts "\e[2m  REC not yet started, but please pick up tempo."
      puts

      blink_beats ts_play_start, wait_thr

      # sound of last beat does not include silence after pluck; so when we start recording
      # now, we are safe ahead of next expected play by user

      len_rec = @secs_per_beat * ( 1.0 - frac_sound + @beats_keep + @beats_outro )
      wait_thr = Thread.new do
        cmd_rec = if $testing
                    'sleep 1000'
                  else
                    "sox -d -q -r #{$conf[:sample_rate]} #{@recording2}"
                  end
        rec_pid = Process.spawn cmd_rec

        # wsl2: the starting point of recorded sound seems unsure or volatile (probably not
        # sox fault); it might even be before the actual sox-command is started. Therefore we
        # do the timing externally (SIGHUB) and take the last secs as appropriate (see also
        # below)

        # extra secs to allow for startup of sox
        sleep len_rec + 1

        Process.kill('HUP', rec_pid)
        Process.wait(rec_pid)
        err("sound process had problems: #{$?}") if $?.exitstatus != 0 && $?.termsig != Signal.list['HUP']
      end

      puts "\r\e[2m  Beat  ?"
      puts
      puts "\e[0;101m - REC ON - \e[0m\e[K"
      puts

      ts_start_outro = if $testing
                         # not sure why this is necessary; but anyway ...
                         Time.now.to_f + 2
                       else
                         ts_play_start + @secs_per_beat * ( @beats_intro + @beats_keep )
                       end

      # now wait for ts_start_outro to show marker again
      sleep ts_start_outro - Time.now.to_f

      blink_beats ts_play_start, wait_thr, ' ... keep on playing ... still in time?',
                  @beats_intro + @beats_keep + @beats_outro

      print "\e[2A\r\e[K\e[0m\e[92m"
      txt = '  REC done.'
      txt.each_char do |c|
        print c
        sleep 0.015
      end
      sleep 0.3
      puts "\e[0m"

      # see remark about wsl2 above, for reasoning
      total = Sound::sox_query(@recording2, 'Length').to_f.round(2)
      if !$testing && total < len_rec
        puts "\n\n\n\n  \e[0mWARNING: total recorded #{total} is less than needed #{len_rec.round(2)}; maybe try 'harpwise tools diag' for some insight and hints\n\n" unless $warned_for_short_rec
        $warned_for_short_rec = true
        Util::sys "sox #{@recording2} #{@recording}"
      else
        Util::sys "sox #{@recording2} #{@recording} trim #{total - len_rec}"
      end

      true
    end

    def extract_beats
      # get frequency content
      times_freqs = Util::sys("aubiopitch --bufsize %s --hopsize %s --pitch %s -i #{@recording}" % [$aubiopitch_sizes[$opts[:time_slice]], $conf[:pitch_detection]].flatten, $sox_fail_however).lines.map {|l| l.split.map {|x| Float(x)}}

      # compute timestamps of desired hole
      hole_was = hole = nil
      hole_started_at = nil
      holes_in_a_row = 0
      beats_found = Array.new
      times_freqs.each do |t, f|
        hole_was = hole
        hole, = Theory::describe_freq(f)
        if hole == $typical_hole
          hole_started_at = t if hole != hole_was
          holes_in_a_row += 1
          beats_found << hole_started_at if holes_in_a_row == 4
        else
          holes_in_a_row = 0
        end
      end

      # discard first sample, because it might have been cut off
      beats_found.shift
      first = beats_found[0]
      beats_found.map! {|x| x - first}
      diffs = beats_found.each_cons(2).map {|xs| xs[1] - xs[0]}
      # sanity check
      diffs.select! {|d| ( 60 / d > @bpm / 2 ) && ( 60 / d < @bpm * 2 )}

      3.times do
        puts
        sleep 0.02
      end
      puts "\e[2mAnalysis:\n---------\n\n"

      # plot results
      if beats_found.length >= 3
        beats_expected = (0...beats_found.length).to_a.map {|x| x * @secs_per_beat}
        maxchars = ($term_width - 40) * 0.8
        scale = maxchars / beats_expected[-1]
        [['E', "\e[0m\e[34m  Expected:", beats_expected],
         ['Y', "\e[0m\e[32mYou played:", beats_found]].each do |char, label, beats|
          print "  #{label}  "
          nchars = 0
          # this could be done simpler, but then rounding-errors may add up
          beats.each do |beat|
            while nchars < ((beat - beats[0]) * scale).round
              print '.'
              nchars += 1
            end
            print char
            nchars += 1
          end
          print "    \e[0m\e[2m(%.2f s)" % beats[-1]
          puts "\e[0m\n"
          sleep 0.2
        end
        bpms = diffs.map {|d| 60.0 / d}
        @bpm_avg = ( bpms.sum / bpms.length ).round(1)
        @bpm_std_dev = Math.sqrt(bpms.map {|b| (b - @bpm_avg )**2}.sum / bpms.length).round(1)
        missed_pct = 100 * (@bpm_avg - @bpm).abs / @bpm
        beats_lost = [@beats_keep + @beats_outro - beats_found.length, 0].max
        dev_pct = 100 * @bpm_std_dev / @bpm_avg
        @grades = Hash.new
        @grades[:bpm_average] = if missed_pct < 2
                                  1
                                elsif missed_pct < 3
                                  2
                                elsif missed_pct < 4
                                  3
                                elsif missed_pct < 8
                                  4
                                else
                                  5
                                end
        @grades[:bpm_variation] = if dev_pct < 2
                                    1
                                  elsif dev_pct < 4
                                    2
                                  elsif dev_pct < 6
                                    3
                                  elsif dev_pct < 8
                                    4
                                  else
                                    5
                                  end
        @grades[:beats_lost] = if beats_lost < 2
                                 1
                               elsif beats_lost < 3
                                 2
                               elsif beats_lost < 5
                                 3
                               elsif beats_lost < 5
                                 4
                               else
                                 5
                               end
        @grade = @grades.values.max
        @grade_reasons = @grades.keys.select do |k|
          @grades[k] == @grade
        end.map do |r|
          { bpm_average: 'average BPM',
            bpm_variation: 'variation in BPM',
            beats_lost: 'lost beats' }[r] || raise('Internal error')
        end
        @grade_reasons[0].prepend( @grade == 1 ? '            All Perfect: ' : '  These could be better:  ')
        puts
        puts "  On average:  #{@bpm_avg} ± #{@bpm_std_dev}  BPM\e[2m"
        puts "    Expected:  #{@bpm}"
        sleep 0.1
        puts
        puts "   Num beats:  #{beats_found.length}\e[2m"
        puts "    Expected:  #{@beats_keep} + #{@beats_outro} = #{@beats_keep + @beats_outro}\e[0m"
        sleep 0.1
        puts
        print '   Overall grade (1-5) is:  '
        print(' ' * [$term_width / 2 - 42, 0].max)
        puts "\e[0m\e[#{@@grade_colors[@grade]}m #{@@grade_names[@grade]} \e[0m     (#{@grade})\e[2m" % [@bpm_avg, @bpm_std_dev]
        puts
        puts '  ' + @grade_reasons.join(', ')
      else
        puts '  Too few beats recorded.'
        @bpm_avg = @bpm_std_dev = nil
      end
    end

    def show_history
      @@history << "\e[0m\e[2m%5.1f ± %3.1f  BPM ,   \e[1m\e[#{@@grade_colors[@grade]}m#{@@grade_names[@grade]}\e[0m\e[2m (#{@grade})" % [@bpm_avg, @bpm_std_dev] if @bpm_avg
      return unless @@history.length > 1

      puts
      text = 'Press any key for history of grades ...'
      print "\e[0m\e[32m#{text}\e[0m"
      Interact::one_char
      text.length.times do
        print "\b \b"
        sleep 0.01
      end
      print "\e[2m"
      'History:'.each_char do |c|
        print c
        sleep 0.02
      end
      print "\e[K\n--------\n\n"
      sleep 0.05
      puts '  History of results (including most recent) with the current set of parameters so far:'
      @@history.each do |h|
        puts "    #{h}\e[0m"
        sleep 0.02
      end
    end

    def blink_beats ts_start, wait_thr, add_text = nil, max_beat = 1000
      ts_beat_start = Time.now.to_f
      ticks_per_beat = 10
      this_beats = 0
      beat_prev = -1
      colors = [92, 0, 0, 92, 32, 2, 2, 2, 2, 32]
      cols = colors.clone
      templ = "  \e[0m\e[%dm%4s %2s"
      begin
        tntf = Time.now.to_f
        beat = ((tntf - ts_start) / @secs_per_beat).to_i
        if beat != beat_prev
          cols = colors.clone
          tick = 0
          ts_beat_start = Time.now.to_f
          beat_prev = beat
          this_beats += 1
        end
        tick += 1
        print "\r"
        alive = wait_thr.alive?
        # end dim in any case
        cols = [2] unless alive
        cols = [2] if beat + 1 > max_beat
        if cols.length > 0
          print "\e[0m" + templ % [cols.shift, 'Beat', [beat + 1, max_beat].min.to_s]
        else
          print templ % [0, '    ', '']
        end
        print "\e[0m\e[2m" + add_text if add_text && this_beats > 1
        print "\e[K"

        tntf = Time.now.to_f
        ts_tick_end = ts_beat_start + (tick + 1) * @secs_per_beat / ticks_per_beat
        raise 'Internal error: worked too long' if ts_tick_end < tntf

        sleep ts_tick_end - tntf
      end while alive
    end
  end

  class HearTempo < Flavour
    $q_class2colls[self] = %w[no-mic]

    @@choices = { easy: %w[70 90 110 130 150],
                  hard: %w[50 60 70 80 90 100 110 120 130 140 150 160 170 180] }

    def initialize first_round
      super

      @choices = @@choices[$opts[:difficulty]].clone
      @choices_orig = @choices.clone
      @num_beats = 8

      begin
        @solution = @choices.sample
      end while @@prevs.include?(@solution)
      @@prevs << @solution
      @@prevs.shift if @@prevs.length > 2

      @prompt = 'Choose the Tempo you have heard:'
      @help_head = 'Tempo'
      @sample, = ModeQuiz::quiz_generate_tempo('s', Integer(@solution), @num_beats, 0.5)
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", one tempo out of #{@@choices[$opts[:difficulty]].length}"
    end

    def issue_question
      puts "\e[34mPlaying #{@num_beats} beats of tempo to find\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      sleep 0.1
      Interact::make_term_immediate
      $ctl_kb_queue.clear
      ::Players::play_recording_and_handle_kb @sample
      Interact::make_term_cooked
    end

    def help2
      puts 'For help, choose one of the answer-tempos to be played:'
      Choose::prepare_for
      answer = Choose::choose_interactive('Tempo to compare:',
                                          @choices.map {|x| "compare-#{x}"}) do |tag|
        "compare with #{@help_head} #{tag_desc(tag)}"
      end
      Choose::clean_up
      if answer
        help, = ModeQuiz::quiz_generate_tempo('h', Integer(answer.gsub('compare-', '')), @num_beats, 0.5)
        puts "\nPlaying #{@num_beats} beats in tempo #{answer} bpm"
        Interact::make_term_immediate
        $ctl_kb_queue.clear
        ::Players::play_recording_and_handle_kb help
        Interact::make_term_cooked
      else
        puts "\nNo Tempo selected to play.\n\n"
      end
      puts "\n\e[2mDone with compare, BACK to original question.\e[0m"
    end

    def help2_desc
      ['.help-compare', 'Play one of the choices']
    end
  end

  class NotInScale < Flavour
    $q_class2colls[self] = %w[scales no-mic]

    def initialize first_round
      super

      @scale_name = $all_quiz_scales[$opts[:difficulty]].sample
      @scale_holes, = Cfg::read_and_parse_scale(@scale_name, $harp)
      @scale_semis = @scale_holes.map {|h| $harp[h][:semi]}

      # choose one harp-hole, which is not in scale but within range or nearby
      holes_notin = $harp_holes - @scale_holes

      # Remove holes above and below scale
      holes_notin.shift while holes_notin.length > 0 &&
                              $harp[holes_notin[0]][:semi] < $harp[@scale_holes[0]][:semi]
      holes_notin.pop while holes_notin.length > 0 &&
                            $harp[holes_notin[-1]][:semi] > $harp[@scale_holes[-1]][:semi]
      # We might still pick a hole equivalent to a scale hole (e.g. -2 vs +3) so check and
      # loop
      begin
        @hole_notin = holes_notin.sample
      end while @scale_semis.include?($harp[@hole_notin][:semi])

      @holes = @scale_holes.shuffle
      @scale_holes_shuffled = @holes.clone
      @holes[rand(@holes.length)] = @hole_notin

      # hide holes as h1, h2, ...
      @hide = @holes.each_with_index.map {|h, i| [h, "h#{i + 1}"]}.to_h
      @hide[(@scale_holes - @holes)[0]] = 'h0'
      @choices = @holes.map {|h| @hide[h]}
      @choices_orig = @choices.clone
      @solution = @hide[@hole_notin]
      @prompt = "Which hole does not belong to scale '#{@scale_name}'?"
      @help_head = 'Hole (in disguise)'
    end

    def self.describe_difficulty
      Flavour.difficulty_head +
        ", choosing one of #{$all_quiz_scales[$opts[:difficulty]].length} scales"
    end

    def after_solve
      puts
      puts "Playing note #{@solution}, hole #{@hole_notin}, that was foreign in scale #{@scale_name}:"
      sleep 0.1
      play_hons(hons: [@hole_notin])
      puts
      sleep 0.5
      puts 'And these are the holes of the modified scale:'
      puts
      lines = ['', '']
      @holes.each do |hole|
        lines[0] += hole + '  '
        lines[1] += @hide[hole].ljust(hole.length) + '  '
      end
      puts lines[0]
      puts "\e[2m" + lines[1] + "\e[0m"
    end

    def issue_question
      puts "\e[34mPlaying scale \e[94m#{@scale_name}\e[34m modified: shuffled and one note replaced by a foreign one\e[0m"
      puts "\e[2m" + self.class.describe_difficulty + "\e[0m"
      play_hons(hons: @holes, hide: @hide)
    end

    def help2
      puts 'Play notes of modified scale in ascending order:'
      @holes.sort {|a, b| $harp[a][:semi] <=> $harp[b][:semi]}
      play_hons(hons: @holes.sort {|a, b| $harp[a][:semi] <=> $harp[b][:semi]},
                hide: @hide)
    end

    def help2_desc
      ['.help-play-mod-asc', 'Play holes of modified scale in ascending order']
    end

    def help3
      puts 'Playing original scale in ascending order:'
      play_hons(hons: @scale_holes, hide: :all)
    end

    def help3_desc
      ['.help-play-orig-asc', 'Play original scale ascending']
    end

    def help4
      puts 'Playing original scale shuffled, just like the question:'
      play_hons(hons: @scale_holes_shuffled, hide: :all)
    end

    def help4_desc
      ['.help-play-orig-shuf', 'Play original scale shuffled']
    end

    def help5
      puts "Play and show original scale shuffled ('h0' is the foreign hole):"
      play_hons(hons: @scale_holes_shuffled, hide: @hide)
    end

    def help5_desc
      ['.help-show-orig-shuf', 'Kind of solve: Play and show original scale shuffled']
    end
  end
end
