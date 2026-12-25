#
#  Some non-interactive tools
#

module ModeTools
  extend self

  def do_tools to_handle
    $lick_file ||= Licks::get_lick_file

    # common error checking
    Util::err_args_not_allowed(to_handle) if %w[edit-config chords].include?($extra) && to_handle.length > 0

    case $extra
    when 'change-harp'
      tool_change_harp to_handle
    when 'match-harps'
      tool_match_harps to_handle
    when 'shift'
      tool_shift to_handle
    when 'shift-to-groups'
      tool_shift_to_groups to_handle
    when 'keys'
      tool_key_positions to_handle
    when 'spread-notes'
      tool_spread_notes to_handle
    when 'make-scale'
      tool_make_scale to_handle
    when 'search-holes-in-licks'
      tool_search_holes_in_licks to_handle
    when 'search-lick-in-scales'
      tool_search_lick_in_scales to_handle
    when 'search-scale-in-licks'
      tool_search_scale_in_licks to_handle
    when 'search-chords'
      tool_search_chords to_handle
    when 'licks-from-scale'
      tool_licks_from_scale to_handle
    when 'chart', 'charts'
      tool_chart to_handle
    when 'edit', 'edit-licks'
      tool_edit_lick to_handle
    when 'edit-config'
      tool_edit_file $early_conf[:config_file_user], to_handle
    when 'edit-jam'
      tool_edit_jam to_handle
    when 'transcribe'
      tool_transcribe to_handle
    when 'translate'
      tool_translate to_handle
    when 'notes-major', 'notes'
      tool_notes to_handle
    when 'all-intervals', 'all-inters'
      tool_all_intervals to_handle
    when 'interval', 'inter'
      puts
      s1, s2 = ModePlay::normalize_interval(to_handle)
      ModePrint::print_interval s1, s2
      puts
    when 'progression', 'prog'
      tool_progression to_handle
    when 'chords'
      tool_chords
    when 'diag', 'diag1'
      tool_diag1
    when 'diag2'
      tool_diag2
    when 'diag3'
      tool_diag3
    when 'diag-hints'
      tool_diag_hints
    when 'utils', 'utilities'
      tool_utils
    else
      raise "Internal error: unknown extra '#{$extra}'"
    end
  end

  def tool_key_positions to_handle
    if $opts[:brief]
      err 'This tool does not accept arguments, if option --brief is present' if to_handle.length > 0
      puts
      puts "\e[2mMatching keys of most common richter harmonicas,\nplayed in second position, with keys of songs:"
      puts
      puts "\e[2m  Harp\e[0m      G   A   C   D"
      puts "\e[2m  Song\e[0m      D   E   G   A"
      puts
      puts
      return
    end

    err "Can handle only one or two (optional) arguments, not these: #{to_handle}" if to_handle.length > 2
    err "Key (#{$key}) already given earlier on commandline, so only one additional argument ist allowed to specify the song. However, commandline has these #{to_handle.length} arguments: #{to_handle}" if $args_source_of[:key] == 'command-line' && to_handle.length > 1

    # reshuffle to allow unified handling
    to_handle.unshift($key) if $args_source_of[:key] == 'command-line'

    harp_key = $key
    harp_color = "\e[0m"
    harp_color_distinct = false

    song_key = nil
    song_color = ''

    if to_handle.length >= 1 && !%w(. -).include?(to_handle[0])
      circle_key = harp_key = to_handle[0].downcase
      err "Harp-key   #{to_handle[0]}   is neither '.' nor '-' nor any known key  #{$conf[:all_keys].join('  ')}" unless $conf[:all_keys].include?(harp_key)
      harp_color = "\e[0m\e[32m\e[7m"
      harp_color_distinct = true
    end

    if to_handle.length >= 2 && !%w(. -).include?(to_handle[1])
      song_key = to_handle[1].downcase
      err "Song-key   #{to_handle[1]}   is neither '.' nor '-' nor any known key  #{$conf[:all_keys].join('  ')}" unless $conf[:all_keys].include?(song_key)
      song_color = "\e[0m\e[34m\e[7m"
    end

    lines = File.read("#{$dirs[:install]}/resources/keys_positions.txt").lines
    harp_idx = 0
    lines.each do |line|
      next unless line['%s']
      break if line.split('|')[1].downcase.match?(/\b#{harp_key}\b/)

      harp_idx += 1
    end

    circle = []
    circle_key ||= song_key
    if circle_key
      # construct numbers for circle of fifth
      extract = lines
                # omit headings and hlines
                .select {|l| l['%s']}
                .map do |l|
        l
          .split('|')[1..-3]
          .map {|f| f.tr(' ', '').upcase}
      end
      # As a reference: extract looks like this:
      # [["G", "D", "A", "E"],
      #  ["GS,AF", "DS,EF", "AS,BF", "F"],
      #  ...
      #  ["FS,GF", "CS,DF", "GS,AF", "DS,EF"]]

      # Start with initial key
      wanted = circle_key.upcase
      # untile have numbered eachkey
      12.times do
        extract.each_with_index do |line, idx|
          next unless line[0].split(',').include?(wanted)

          circle << idx
          # When goal found in the first cell of a row, then set the second cell of this row
          # as the new goal
          wanted = line[1].split(',')[0]
          break
        end
      end
    end

    puts
    puts "\e[0m\e[2mAbout the tool '#{$extra}':"
    puts
    puts $extra_desc.lines.map {|l| '  ' + l}
    puts
    puts "Examples of what to read from the table below:"
    puts
    puts "  - Each row is one harp-key (given in first column) and each column is"
    puts "    one position to play in. Then, in the cell given by row and column,"
    puts "    find the respective key of the song. Example: a C-harp (row) in third"
    puts "    position (column) may be used to play a song in D (cell)"
    puts "  - The song key in 4th position (4th column) also gives the relative minor"
    puts "    with respect to the first column (key of harp)"
    puts '  - For a given harp-row, the columns for pos 1 or 2 are blow and draw chords'
    puts "    respectively; e.g. for an A-harp the draw-chord is E"
    if circle_key
      puts "  - Circle of fifth (i.e. positions) starting from key  #{circle_key.capitalize}  can be followed"
      puts "    either in its respective row or with the numbers at line start"
    end
    puts
    puts "Layout: each row one harp-key, each column one position, then song-key in cells"
    clauses = []
    clauses << "row for harp-key #{harp_color} #{harp_key.capitalize} \e[0m\e[2m in #{harp_color}green\e[0m\e[2m" if harp_color_distinct
    clauses << "cells for song-key #{song_color} #{song_key.capitalize} \e[0m\e[2m in #{song_color}blue\e[0m\e[2m" if song_key
    if clauses.length > 0
      print "Colors: "
      puts clauses.join(" ; ")
    else
      puts 'No coloring of cells, because no argument has been given'
    end

    print "\e[0m"
    puts
    idx = 0
    lines.each do |line|
      if line['%s']
        if cidx = circle.index(idx)
          print "\e[2m%2d\e[0m" % (cidx + 1)
        else
          print '  '
        end
        line = colorize_word_cell(line, song_key, song_color,
                                  idx == harp_idx ? harp_color : "\e[0m")
        print line.chomp % (idx - harp_idx).to_s.rjust(3)
        print "\e[0m"
        puts
        idx += 1
      else
        print "  \e[0m\e[2m" + line + "\e[0m"
      end
    end
    puts
  end

  def tool_spread_notes notes
    unless $opts[:brief]
      puts
      puts "\e[2mAll holes, that produce the given notes in any octave:"
      puts "As a chart:\e[0m"
      puts
    end
    notes.map! {|n| n.gsub(/\d+$/, '')}
    notes.each do |note|
      err "Note   #{note}   is unknown among   #{$conf[:all_keys].join('  ')}" unless $conf[:all_keys].include?(note)
    end
    notes.map! {|n| Theory::sf_norm(n + '4')[0..-2]}
    holes = Array.new
    notes.each do |note|
      holes.append(*$bare_note2holes[note])
    end
    holes.sort_by! {|h| $harp[h][:semi]}.map! {|h| $harp[h][:canonical]}.uniq!

    if $opts[:brief]
      puts holes.join('  ')
      exit
    end

    ModePrint::print_chart_with_notes notes, strip_octave: true
    puts
    puts "\e[2mAs a list (usable as an adhoc scale):\e[0m"
    puts
    puts '  ' + holes.join('  ')
    puts
  end

  def tool_make_scale holes
    err 'Need at least one hole as an argument' if holes.length == 0
    holes.each do |hole|
      err "Argument '#{hole}' is not a hole of a #{$type}-harp:   #{$harp_holes.join('  ')}" unless $harp_holes.include?(hole)
    end
    holes = holes.uniq.sort_by {|h| $harp[h][:semis]}
    room = "\n\n\e[2A"
    line = "\n" + ' ' * ( $term_width / 8 ) + "\e[2m" + '-' * ( $term_width / 2 ) + "\e[0m\n\n"
    cont = { 'holes' => holes }
    puts
    puts 'Creating new user-defined scale from given holes and from answers to a few questions ...'

    print line
    print room
    print 'Please enter name of the new scale (required): '
    sname = gets.chomp.strip.gsub(/[^[:print:]]/, '').downcase
    err "Given new name   '#{sname}'   contains spaces" if sname[' ']
    err "Given new name   '#{sname}'   is too short (must be three chars or more)" if sname.length < 3
    err "Given new name   '#{sname}'   is already the name of an existing builtin scale; these builtin scales cannot be overwritten. Try   'harpwise print scales'   for a list of all known scales." if $all_scales.include?(sname) && !$scale2file[sname][$dirs[:data]]
    sfile = $scale_files_templates[1] % [$type, sname, 'holes']
    if File.exist?(sfile)
      puts
      puts "Look, the new user-defined scale   '#{sname}'   already exists as a file:\n\n  \e[2m#{sfile}\e[0m"
      puts
      puts 'Do you want to overwrite it?'
      print room
      print "Enter 'y' to overwrite, anything else to cancel: "
      answer = gets.chomp.strip
      if answer != 'y'
        puts
        puts 'Creation of new scale has been canceled.'
        puts
        puts
        exit
      end
    end

    print line
    print room
    print 'Please enter 1-2 char short name for the new scale (empty to omit): '
    short = gets.chomp.strip.gsub(/[^[:print:]]/, '')
    err "Given short name   '#{short}'   contains spaces" if short[' ']
    err "Given short name   '#{short}'   is too long (must be 1-2 chars)" if short.length > 2
    cont['short'] = short if short.length > 0

    print line
    print room
    print "Please enter description for the new scale\n(multiple words, less than 80 chars, empty to omit): "
    desc = gets.chomp.strip.gsub(/[^[:print:]]/, '')
    err "Given description   '#{desc}'   is too long (#{desc.length} chars > 80)" if desc.length > 80
    cont['desc'] = desc if desc.length > 0

    print line
    print room
    ycont = YAML.dump(cont)
    File.write(sfile, "#\n# User-defined scale\n#\n" + ycont )
    puts 'This content:'
    puts
    puts "\e[2m#{ycont}\e[0m"
    puts
    puts "has been written to:\n\n  \e[2m#{sfile}\e[0m"
    puts
    puts "\e[2m(if later you want to remove the scale, just remove this file)\e[0m"
    puts
    puts "New scale   \e[32m'#{sname}'\e[0m   with #{holes.length} holes has been created."
    puts
    puts
  end

  def colorize_word_cell plain, word, color_word, color_normal
    colored = "\e[0m\e[2m"
    plain.strip.split('|').each_with_index do |field, idx|
      colored += if word && idx >= 1 && field.downcase.match?(/\b#{word}\b/)
                   color_word
                 else
                   color_normal
                 end
      colored += field + "\e[0m\e[2m|\e[0m"
    end
    colored + "\n"
  end

  def tool_change_harp to_handle
    err "Need at least two additional arguments: a second key and at least one hole (e.g. 'g -1'); '#{to_handle.join(' ')}' is not enough\nA complete invocation, e.g. could read:    harpwise tools transpose d f +4 -3/ -3/ -3/" unless to_handle.length > 1

    key_other = to_handle.shift
    err "Second key given '#{key_other}' is invalid" unless $conf[:all_keys].include?(key_other)
    dsemi = Theory::diff_semitones($key, key_other, strategy: :g_is_lowest)
    to_handle.each do |hole|
      err "Argument '#{hole}' is not a hole of a #{$type}-harp:   #{$harp_holes.join('  ')}" unless $harp_holes.include?(hole)
    end

    puts
    puts "Moving holes and notes from key \e[32m#{$key}\e[0m to \e[32m#{key_other}\e[0m"
    puts "difference between harps is #{Theory::describe_inter_semis(dsemi)};"
    puts 'holes change but notes stay the same:'
    puts
    puts
    cols = Array.new
    cols << ['Holes given', 'Notes', 'Holes changed', 'Oct up', 'Oct down']
    to_handle.each do |hole|
      cols << [hole,
               $harp[hole][:note],
               [0, +12, -12].map do |shift|
                 $semi2hole[$harp[hole][:semi] + dsemi + shift] || '*'
               end].flatten
    end
    print_transposed(cols, [2])
    puts
  end

  def tool_match_harps to_handle
    err 'Need at least one hole or note as an argument' if to_handle.length == 0
    details_script_name = "#{$dirs[:data]}/match_harps_details.sh"
    details_script = File.open(details_script_name,'w',0744)
    details_script.write <<~END_OF_HEAD
    #!/bin/bash\n
    echo
    echo "Printing details for this invocation of harpwise:"
    echo
    echo "   #{$full_command_line}"
    echo
    echo "at #{Time.now.to_s}"
    echo
    echo "For all keys (unshifted/shifted up/down), that contain"
    echo "all given notes (maybe supplied as holes), printing"
    echo "all the respective holes giving the same notes"
    echo
    echo

END_OF_HEAD

    semis_wanted_unshifted_all = to_handle.map do |hon|
      semi = Theory::note2semi(hon, 2..8, true) || ($hole2note[hon] && Theory::note2semi($hole2note[hon], 2..8, true))
      err "Argument '#{hon}' is neither a note (e.g. a4 or ds6) nor a hole of a #{$type}-harp:   #{$harp_holes.join('  ')}" unless semi
      semi
    end
    to_handle_as_notes = [-1,0,1].map do |ocs|
      [ocs,
       semis_wanted_unshifted_all.map {|semi| Theory::semi2note(semi + 12 * ocs)}]
    end.to_h
    semis_wanted_unshifted = semis_wanted_unshifted_all.sort.uniq
    missing = nil

    hole_set_sets = { 'all holes' => ['all'],
                      'no bends' => %w[draw-full blow-full] }

    puts "\e[2m"
    puts "Trying to fit the #{to_handle.length} holes given (#{semis_wanted_unshifted.length} uniq) from key of  #{$key}"
    puts 'onto harmonicas of all keys; using hole sets '
    puts '   ' + hole_set_sets.keys.map {|s| "'#{s}'"}.join('  and  ')
    puts 'Also trying to shift up or down one octave'
    puts 'Reporting best matches only, ranked by number of uniq missing holes'
    puts 'and size of hole-set tried'
    puts
    puts 'To get the actual holes to play, use:  harpwise print KEY -b NOTES_BELOW'
    puts
    puts '  unshifted:    ' + to_handle_as_notes[0].join(' ')
    puts '  octave up:    ' + to_handle_as_notes[1].join(' ')
    puts '  octave down:  ' + to_handle_as_notes[-1].join(' ')
    puts
    puts "or run   #{details_script_name}\nfor the cases marked with '-->' below"
    puts "\e[0m"

    to_print = Array.new
    to_script = Array.new
    to_script_count = 0
    
    # Also try one octave up and down
    [0, 1, -1].each do |octave_shift|

      semis_wanted = semis_wanted_unshifted.map {|semi| semi + octave_shift * 12}
      missing = []

      # try all known harp keys
      $all_harp_keys.each do |key|
        # change key
        $key = key
        Cfg::set_global_vars_late
        Cfg::set_global_musical_vars shortcut_licks: true

        # try plain, then all holes
        hole_set_sets_semis = hole_set_sets.map do |name, hole_sets|
          semis_avail = hole_sets.map do |hole_set|
            $named_hole_sets[hole_set].map do |hole|
              Theory::note2semi($hole2note[hole], 2..8, true)
            end
          end.flatten.sort.uniq
          [name, semis_avail]
        end.to_h

        hole_set_sets_semis.each do |name_avail, semis_avail|
          semis_missing = semis_wanted - semis_avail
          missing << [semis_missing.length, semis_avail.length, $key, name_avail]
        end
      end  ## $all_harp_keys.each

      ranked = missing.sort do |a, b|
        # sort by semis_missing.length ascending and semis_avail.length descending
        2 * ( a[0] <=> b[0] ) + ( a[1] <=> b[1] )
      end

      # ranked.group_by {|x| x[0]}.to_a may look like this:
      #
      # [[0, [[0, 31, "c", "all holes"]]],
      #  [1,
      #   [[1, 31, "g", "all holes"],
      #      ...
      #  [8,
      #   [[8, 19, "cs", "plain draw and blow"],
      #      ...
      #    [8, 19, "fs", "plain draw and blow"]]]]      

      ranks_to_print = 0
      ranked.group_by {|x| x[0]}.to_a.each do |num_missing, details_per_rank|
        # details_per_rank may look like (copied from above)
        #   [[1, 31, "g", "all holes"],
        #      ...
        #    [1, 31, "b", "all holes"]]],
        
        break if num_missing == semis_wanted.length
        break if num_missing > 2 + semis_wanted.length / 2 && !$opts[:verbose]
        break if ranks_to_print > 1 && !$opts[:verbose]
        break if ranks_to_print > 0 && $opts[:brief]

        details_per_rank.group_by {|d| d[3]}.each do |name_avail, details_per_avail|
          # details_per_avail the same as written above like:
          # missing << [semis_missing.length, semis_avail.length, $key, name_avail]
          to_print << [octave_shift, num_missing,
                       details_per_avail.map {|d| d[2]}.sort_by {|k| Theory::note2semi(k + '4')}.uniq.join('  '),
                       name_avail]
        end

        ranks_to_print += 1
        
      end  ## loop over ranked and grouped
      
    end  ## each octave_shift

    puts
    print "Results:"
    puts ($opts[:verbose] ? '' : "            \e[2m(far-off omitted, use -v to see all)\e[0m")
    puts
    cwidts = [2,3].to_a.map {|n| [n, [10, to_print.map {|tp| tp[n].length}.max].max]}.to_h
    def_col = "\e[0m"
    line_col = "\e[2m"
    line_rpl = ['|', line_col + '|' + def_col]
    arrow_rpl = ['-->', line_col + '-->' + def_col]
    hline = line_col + '  |--------+-----------+' + '---'.rjust(cwidts[2] + 2,'-') + '+' + '---'.rjust(cwidts[3] + 2,'-') + '|' + def_col
    puts ('  | octave | num holes | ' + 'harp keys'.ljust(cwidts[2]) + ' | ' + ' hole set'.rjust(cwidts[3]) + ' |').gsub(*line_rpl)
    puts ('  |  shift |   missing | ' + '          '.rjust(cwidts[2]) + ' | ' + '          '.rjust(cwidts[3]) + ' |').gsub(*line_rpl)
    ocs_prev = nil
    puts hline if $opts[:verbose]
    to_print.each do |ocs, nmiss, keys, name_avail|
      puts hline unless $opts[:verbose]
      ccols = []
      ccols[0] = ( ocs == ocs_prev ? "\e[2m" : '' )
      ccols[1] = ccols[2] = "\e[0m"
      ccols[3] = "\e[2m"
      puts ('  |' + ccols[0] + %w(down none up)[ocs + 1].rjust(7) + def_col +
            ' |' + ccols[1] + ((nmiss == 0 ? '-->    ' : '') + nmiss.to_s).rjust(10) + def_col +
            ' | ' + ccols[2] + keys.ljust(cwidts[2]) + def_col +
            ' | ' + ccols[3] + name_avail.rjust(cwidts[3]) + def_col + ' |').gsub(*line_rpl).gsub(*arrow_rpl)
      if nmiss == 0
        to_script << 'figlet '+ ['down one oct', 'unshifted', 'up one oct'][ocs + 1] if ocs_prev != ocs
        keys.split.each do |key|
          to_script << "figlet #{key}"
          to_script << "#{$0} print -b #{key} #{to_handle_as_notes[ocs].join(' ')}"
          to_script_count += 1
        end
        to_script << ''
      end
      ocs_prev = ocs
    end
    puts
    puts
    to_script << "echo\necho 'Printed details for #{to_script_count} cases in total.'\necho\n"
    details_script.write(to_script.join("\n") + "\n")
    details_script.close
  end

  def tool_shift to_handle
    to_handle, _, dsemi = tools_shift_helper(to_handle)

    puts
    puts "Shifting holes by #{Theory::describe_inter_semis(dsemi)}:"
    puts
    puts
    cols = Array.new

    heads = ['Holes or']
    cols << ['Notes given', 'as notes', 'Holes shifted', 'Notes shifted', 'Oct up', 'Oct down']
    to_handle.each do |hon|
      note = $harp.dig(hon, :note) || hon
      cols << [hon,
               note,
               Theory::semi2note(Theory::note2semi(note) + dsemi),
               [0, +12, -12].map do |shift|
                 $semi2hole[Theory::note2semi(note) + dsemi + shift] || '*'
               end].flatten
      cols[-1][2], cols[-1][3] = cols[-1][3], cols[-1][2]
    end
    print_transposed(cols, [2, 3], heads: heads)
    puts
  end

  def tool_shift_to_groups to_handle
    to_handle, _, dsemi = tools_shift_helper(to_handle)

    puts
    puts "Shifting holes or notes by #{Theory::describe_inter_semis(dsemi)} and showing"
    puts 'all holes, that map to the same bare note (i.e. ignoring octaves)'
    puts
    puts
    cols = Array.new
    heads = ['Holes or', nil, 'Bare note', 'Holes with']
    cols << ['Notes given', 'as notes', 'shifted', 'same bare']
    to_handle.each do |hon|
      note = $harp.dig(hon, :note) || hon
      bare_note_shifted = Theory::semi2note(Theory::note2semi(note) + dsemi)[0..-2]
      cols << [hon,
               note,
               bare_note_shifted]
      $bare_note2holes[bare_note_shifted].each do |hole|
        cols[-1] << hole
      end
    end
    print_transposed(cols, heads: heads)
    puts
  end

  def tools_shift_helper to_handle
    err "Need at least two additional arguments: a number of semitones and at least one hole or note (e.g. '7st -1'); '#{to_handle.join(' ')}' is not enough" unless to_handle.length > 1

    inter = to_handle.shift
    dsemi = $intervals_inv[inter] ||
            ((md = inter.match(/^[+-]?\d+st?$/)) && md[0].to_i) ||
            err("Given argument #{inter} is neither a named interval (one of: #{$intervals_inv.keys.reject {_1[' ']}.join(',')}) nor a number of semitones (e.g. 12st)")

    if to_handle.length == 1
      $all_licks, $licks, $all_lick_progs = Licks::read_licks
      if lick = $all_licks.find {|l| l[:name] == to_handle[0]}
        to_handle = lick[:holes]
      end
    end

    to_handle.reject! {|h| Theory::musical_event?(h)}
    hons = []
    to_handle.each do |hon|
      if Theory::note2semi(hon, 2..8, true) || $harp_holes.include?(hon)
        hons << hon
      else
        err("Argument '#{hon}' is neither   a note   nor   " +
            "a hole of a #{$type}-harp:   #{$harp_holes.join('  ')}" +
            ( to_handle.length == 1 ? '   and not a lick either' : '' ))
      end
    end
    [hons, inter, dsemi]
  end

  def print_transposed cols, emphasis = nil, heads: nil
    # make sure, that all columns have the same number of elements
    maxlen = cols.map(&:length).max
    cols.each do |col|
      col << '' while col.length < maxlen
    end

    max_in_col = Array.new
    cols.each do |cells|
      max = 0
      cells.each do |cell|
        max = [max, cell.length].max
      end
      max_in_col << max
    end

    lines = Array.new(cols[0].length, '')
    cols.each_with_index do |cells, idx_cols|
      cells.each_with_index do |cell, idx_lines|
        lines[idx_lines] += cell.rjust(max_in_col[idx_cols] + 2)
        if idx_cols == 0
          lines[idx_lines] += ( cell.length > 0 ? ': ' : '  ' )
        end
      end
    end

    lines.each_with_index do |line, idx|
      if emphasis
        if emphasis.include?(idx)
          print "\e[0m\e[32m"
        else
          print "\e[2m"
        end
      else
        print "\e[0m"
      end
      if heads && heads[idx]
        puts heads[idx].rjust(max_in_col[0] + 2)
        nil
      end
      puts line
      print "\e[0m\n"
    end
  end

  def tool_search_holes_in_licks to_handle
    err "Need at least one hole to search (e.g. '-1')" unless to_handle.length > 0

    to_handle.reject! {|h| Theory::musical_event?(h)}
    to_handle.each do |hole|
      err "Argument '#{hole}' is not a hole of a #{$type}-harp:   #{$harp_holes.join('  ')}" unless $harp_holes.include?(hole)
    end

    search_canon = to_handle.map {|h| $harp[h][:canonical]}

    puts "\nList of licks containing   \e[0m\e[32m#{to_handle.join(' ')}\e[0m   or equivalent:\n\n"
    count = 0
    maxlen = 0
    $all_licks, $licks, $all_lick_progs = Licks::read_licks

    %i[max print].each do |what|
      $licks.each do |lick|
        lick_holes = lick[:holes].reject {|nh| Theory::musical_event?(nh)}
        lick_canon = lick_holes.map {|h| $harp[h][:canonical]}
        # check if our search appears within lick
        idx = (0..lick_canon.length - search_canon.length)
              .find {|ix| lick_canon[ix, search_canon.length] == search_canon}
        next unless idx

        case what
        when :max
          maxlen = [maxlen, lick[:name].length].max
        when :print
          puts '  ' + lick[:name].rjust(maxlen) + ":\e[2m" +
               # extra padding for non-edge-case
               (idx == 0 ? '' : '  ') +
               [lick_holes[0...idx], ["\e[0m\e[32m "],
                lick_holes[idx, search_canon.length], [" \e[0m\e[2m"],
                lick_holes[idx + search_canon.length..]]
               .flatten.join(' ').strip + "\e[0m"
          count += 1
        end
      end
    end
    puts "\n#{count} matches.\n\n"
  end

  def tool_search_lick_in_scales to_handle
    err "Need at least one lick-name or hole to search (e.g. '-1'); #{to_handle.inspect} is not enough" unless to_handle.length >= 1

    lk_holes = if to_handle.length == 1
                 $all_licks, $licks, $all_lick_progs = Licks::read_licks
                 lick = $all_licks.find {|l| l[:name] == to_handle[0]}
                 err "Given single argument '#{to_handle[0]}' is not the name of a lick" unless lick
                 lick[:holes_wo_events]
               else
                 to_handle.each do |hole|
                   err "Argument '#{hole}' is not a hole of a #{$type}-harp:   #{$harp_holes.join('  ')}" unless $harp_holes.include?(hole)
                 end
                 to_handle
               end
    puts
    puts "\e[32mGiven\e[0m holes: #{lk_holes.join(' ')}"

    lk_holes = lk_holes.map {|h| $harp[h][:canonical]}
                       .uniq
                       .sort {|h1, h2| $harp[h1][:semi] <=> $harp[h2][:semi]}

    # match lick against scales
    mt_scales_all = Array.new
    sc2hole = Hash.new
    $all_scales.each do |scale|
      sc2hole[scale] = Cfg::read_and_parse_scale_simple(scale, $harp)[0]
                          .map {|h| $harp[h][:canonical]}
                          .uniq
                          .sort {|h1, h2| $harp[h1][:semi] <=> $harp[h2][:semi]}
      mt_scales_all << scale if (lk_holes - sc2hole[scale]).empty?
    end


    puts "     unique: #{lk_holes.join(' ')}"
    puts
    puts "Scales containing  \e[32mall\e[0m  given holes:"
    Text::print_in_columns(mt_scales_all, pad: :tabs)
    puts
    puts "\e[32mNow removing\e[0m  each of the given holes to get matches with more scales:"
    puts
    cnt = 0
    lk_holes.each do |hole|
      mt_scales = sc2hole.keys.select {|s| (lk_holes - [hole] - sc2hole[s]).empty?}
      next if mt_scales == mt_scales_all

      puts "Scales containing all given holes but  \e[32m#{hole}\e[0m:"
      Text::print_in_columns(mt_scales, pad: :tabs)
      puts
      cnt += 1
    end
    puts 'Nothing found.' if cnt == 0
    puts
  end

  def tool_search_scale_in_licks to_handle
    err "Need exactly one scale-name as an argument; #{to_handle.inspect} is not enough" unless to_handle.length == 1

    $all_licks, $licks, $all_lick_progs = Licks::read_licks
    sc_holes = Cfg::read_and_parse_scale_simple(to_handle[0], $harp)[0]
                  .map {|h| $harp[h][:canonical]}

    matches_but = Hash.new {|h, k| h[k] = Array.new}

    $licks.each do |lick|
      lk_holes = lick[:holes]
                 .reject {|h| Theory::musical_event?(h)}
                 .map {|h| $harp[h][:canonical]}
                 .uniq
                 .sort {|h1, h2| $harp[h1][:semi] <=> $harp[h2][:semi]}

      # take larger and larger subsets of lick holes
      (1..lk_holes.length).each do |len|
        # go through each subset of size n until we find one that is fully contained in scale
        next unless lk_holes.combination(len).any? do |sbst_holes|
          (sbst_holes - sc_holes).length == 0
        end

        matches_but[lk_holes.length - len] << lick[:name]
      end
    end

    puts
    puts "Given scale  \e[32m#{to_handle[0]}\e[0m , this tool checks for each lick, if all"
    puts 'lick-holes are from the scale.'
    puts
    puts 'However, sometimes 0,1,2, ... (different) holes of the lick are not'
    puts 'from the scale; these cases are listed too.'
    puts
    puts

    (0..matches_but.keys.max).each do |nrm|
      print( nrm == 0 ? "\e[32mall holes:\e[0m" : "\e[32mall but #{nrm} holes:\e[0m" )
      if matches_but[nrm].length > 0
        puts "    \e[2m(#{matches_but[nrm].length} licks)\e[0m"
      else
        puts
      end

      mb = matches_but[nrm]
      if nrm >= 4
        puts '    Too many holes removed, skipping all the rest.'
        puts
        break
      end
      if nrm > 0 && mb.length > $licks.length / 4
        puts '    Too many licks, skipping all the rest.'
        puts
        break
      end
      if matches_but[nrm].length == 0
        puts '    none'
      else
        Text::print_in_columns matches_but[nrm], indent: 4
      end
      puts
    end
    puts
    if $licks.length == $all_licks.length
      puts "\e[2m(all #{$licks.length} licks have been checked)"
    else
      puts "\e[2m(#{$licks.length} licks, selected by tags among a total of #{$all_licks.length}, have been checked)"
    end
    puts
  end

  def tool_licks_from_scale to_handle
    $all_licks, $licks, $all_lick_progs = Licks::read_licks

    th_grouped = to_handle.group_by {|th| Util::recognize_among(th, %i[scale lick])}
    needed = 'Required arguments are a single scale and optionally the name of a single lick'
    err "#{needed}, but no argument at all has been given" if to_handle.length == 0
    err "#{needed}. Cannot handle these: #{th_grouped[false].join(' ')}" if th_grouped[false]
    err "#{needed}. But no scale has been given." unless th_grouped[:scale]
    err "#{needed}. But more than one scale has been given: #{th_grouped[:scale].join(' ')}" if th_grouped[:scale].length > 1
    err "#{needed}. But more than one lick has been given: #{th_grouped[:lick].join(' ')}" if th_grouped[:lick] && th_grouped[:lick].length > 1

    lick_name = th_grouped[:lick]&.at(0)
    scale = th_grouped[:scale][0]
    scale_holes = Cfg::read_and_parse_scale_simple(scale, $harp)[0]
    # _cus stands for canonical, uniq, sorted
    scale_holes_cus = scale_holes.map {|h| $harp[h][:canonical]}.uniq
                                 .sort {|h1, h2| $harp[h1][:semi] <=> $harp[h2][:semi]}


    if lick_name

      lick = $licks.find {|l| l[:name] == lick_name}

      lick_holes_c = lick[:holes_wo_events].map {|h| $harp[h][:canonical]}
      heads = ["lick  #{lick_name}", "scale  #{scale}"]
      max_len = heads.map(&:length).max
      puts
      print heads[0].rjust(max_len) + ':   '
      cnt = 0
      lick[:holes].each do |h|
        if Theory::musical_event?(h) || scale_holes_cus.include?($harp[h][:canonical])
          print "\e[0m\e[32m#{h}\e[0m  "
          cnt += 1
        else
          print "\e[2m#{h}\e[0m  "
        end
      end
      puts
      puts
      puts heads[1].rjust(max_len) + ':   ' + scale_holes.join('  ')
      puts
      pct = (100.0 * cnt / lick_holes_c.length).round(0)
      puts "\e[32m#{cnt}\e[0m of #{lick_holes_c.length} holes (= #{pct} %) are from scale"
      puts
    else

      err "First argument #{scale} is not the name of a scale (any of: #{$all_scales.join(', ')})" unless $all_scales.include?(scale)

      licks_empty_cnt = 0
      Array.new

      licks_ranked = $licks.map do |lick|
        # _c stands for canonical
        lick_holes_c = lick[:holes_wo_events].map {|h| $harp[h][:canonical]}

        if lick_holes_c.length == 0
          licks_empty_cnt += 1
          next
        end

        # using '-' keeps duplicate holes, (as long as they are not from
        # scale, of course); in contrast 'lick_holes_c & scale_holes_cus'
        # does not keep duplicates
        holes_not_in = lick_holes_c - scale_holes_cus

        { name: lick[:name],
          pct_from: ( 100 * ( lick_holes_c.length - holes_not_in.length ) / lick_holes_c.length ).round(0),
          cnt_from: lick_holes_c.length }
      end.compact.sort_by! {|x| [x[:pct_from], x[:cnt_from]]}.reverse

      licks_grouped = licks_ranked.group_by {|l| l[:pct_from] / 20}
      max_group = 5
      min_group = 3
      (0..min_group - 1).each {|p| licks_grouped.delete(p)}

      puts
      puts "#{$licks.length} licks have been checked against scale   #{scale}."
      puts "Below you find the licks, that have   #{min_group * 20}%  or more   of their holes from scale."
      puts 'Licks are grouped and sorted by this percentage, also by their length.'
      puts

      max_group.downto(min_group).each do |group|
        puts
        Text::puts_underlined "#{group * 20}%" + ( group == max_group ? '' : ' or more' ) + ':'
        if !licks_grouped[group] || licks_grouped[group].length == 0
          puts '  none'
        else
          print "\e[32m"
          Text::print_in_columns licks_grouped[group].map {|l| l[:name]}, pad: :tabs
          puts
          puts "\e[0m\e[2mcount: #{licks_grouped[group].length}\e[0m"
        end
        puts
      end
      puts
      puts 'For more details about a single lick, invoke again with its name as an additional argument.'
      puts
    end
  end

  def tool_progression to_handle
    err "Need a base note and some distances to construct a progression, e.g. 'a4 4st 10st'" unless to_handle.length >= 1

    puts
    Text::puts_underlined 'Progression:'
    prog = ModePlay::base_and_delta_to_semis(to_handle)
    holes, notes, abs_semis, rel_semis = ModePrint::get_progression_views(prog)

    Text::puts_underlined 'Holes:', '-'
    ModePrint::print_progression_view holes

    Text::puts_underlined 'Notes:', '-'
    ModePrint::print_progression_view notes

    Text::puts_underlined 'Absolute Semitones (a4 = 0):', '-'
    ModePrint::print_progression_view abs_semis

    Text::puts_underlined 'Relative Semitones to first:', '-'
    ModePrint::print_progression_view rel_semis
  end

  def tool_chords
    puts "\nChords for harp in key of #{$key} played in second position:\n\n"
    st_abs = $maj_sc_st_abs.clone
    # chord-V wraps to next octave, so we need to extend scale
    st_abs << $maj_sc_st_abs[-1] + $maj_sc_st_diff[0]
    # offset for playing in second position i.e. for starting with the fifth note
    offset = st_abs[5 - 1]
    names = %w[i iv v]
    [[1, 3, 5], [4, 6, 8], [5, 7, 9]].each do |chord|
      chord_name = nil
      chord_st = chord.map do |i|
        semi = offset + st_abs[i - 1]
        chord_name = Theory::semi2note($min_semi + semi).capitalize.gsub(/\d+/,'') unless chord_name
        semi -= 12 if $semi2hole[$min_semi + semi - 12]
        semi
      end.sort
      puts "chord-#{names[0]} (#{chord_name}):"
      Text::print_in_columns chord_st.map {|st| $semi2hole[$min_semi + st] || '--'}, pad: :fill
      Text::print_in_columns chord_st.map {|st| Theory::semi2note($min_semi + st)}, pad: :fill
      puts
      names.shift
    end
  end

  def tool_chart to_handle
    puts
    puts
    holes_or_notes, = Util::partition_for_mode_or_amongs(to_handle,
                                                         amongs: %i[hole note],
                                                         extra_allowed: false)

    to_print = [:chart_notes]
    notes = []
    if holes_or_notes.length == 0
      to_print << :chart_scales if $used_scales[0] != 'all'
      if $opts[:ref]
        to_print << :chart_intervals
        to_print << :chart_inter_semis
        $charts[:chart_intervals] = Cfg::get_chart_with_intervals(prefer_names: true)
        $charts[:chart_inter_semis] = Cfg::get_chart_with_intervals(prefer_names: false)
      end
    else
      notes = holes_or_notes.map {|hon| $harp[hon]&.dig(:note) || hon}
    end
    to_print.each do |tp|
      puts tp[6..-1].to_s.capitalize.gsub('_', ' ') + ':'
      if tp == :chart_scales
        puts("\e[2m" +
             $used_scales.map do |sc|
               sc + $scale2short[sc].then do |sh|
                 (sh && (':' + sh)) || ''
               end
             end.join(',') +
             "\e[0m")
      end
      $charts[tp].each_with_index do |row, _ridx|
        print '  '
        row[0..-2].each_with_index do |cell, _cidx|
          if notes.length == 0
            print cell
          elsif notes.include?(cell.strip)
            print cell
          elsif Util::comment_in_chart?(cell)
            print cell
          else
            hcell = ' ' * cell.length
            hcell[hcell.length / 2] = '-'
            print hcell
          end
        end
        puts "\e[0m\e[2m#{row[-1]}\e[0m"
      end
      puts
    end
  end

  def tool_edit_file file, _to_handle = [], lno: nil
    puts "\nInvoking #{$editor} on \e[0m\e[32m#{file}" +
         (lno ? ", line number #{lno}" : '') +
         "\e[0m\n\n"
    sleep 1
    exec($editor + ' ' +
         (lno ? "+#{lno} " : '') +
         file)
  end

  def tool_transcribe to_handle
    err 'need a single argument' if to_handle.length == 0
    err "cannot handle these extra arguments: #{to_handle}" if to_handle.length > 1

    $all_licks, $licks, $all_lick_progs = Licks::read_licks

    puts
    to_play = if File.exist?(to_handle[0])
                puts "Assuming this file is in key of #{$key}; please specify\ncorrect key on command line if not."
                to_handle[0]
              elsif lick = $all_licks.find {|l| l[:name] == to_handle[0]}
                err "Lick #{lick[:name]} has no recording" unless lick[:rec]
                puts "Lick is for harp key of #{lick[:rec_key]}."
                if lick[:rec_key] != $key
                  $key = lick[:rec_key]
                  # change $key, etc
                  Cfg::set_global_vars_late
                  Cfg::set_global_musical_vars
                end
                "#{$lick_dir}/recordings/#{lick[:rec]}"
              else
                err "Given agument '#{to_handle}' is neither a file to play nor the name of a lick"
              end

    puts "\n\e[2mScanning #{to_play} with aubiopitch ...\e[0m"
    cmd = Sound::get_pipeline_cmd(:sox, to_play)
    _, ppl_out_err, wait_thr = Open3.popen2e(cmd)
    good_lines = Array.new
    bad_lines = Array.new
    while wait_thr.alive?
      line = ppl_out_err.gets
      next unless line

      begin
        good_lines << line.split(' ', 2).map {|f| Float(f)}
      rescue ArgumentError
        bad_lines << line
      end
    end
    exst = wait_thr.value.exitstatus
    if good_lines.length == 0 || ( exst && exst != 0 )
      err "Command returnd #{exst} and produced no usable output:\n#{cmd}\n" +
          if bad_lines.length
            bad_lines.map {|l| " >> #{l}"}.join
          else
            ''
          end
    end
    puts "\e[2mdone.\e[0m"

    # for mode tools, we do not require samples generally; so do it late here
    $freq2hole = Cfg::read_samples

    # form batches with he same note
    batched = [[[0, nil]]]
    good_lines.each do |time, freq|
      hole = Theory::describe_freq(freq)[0]
      if hole == batched[-1][-1][1]
        batched[-1] << [time, hole]
      else
        batched << [[time, hole]]
      end
    end

    # minimum number of consecutive equal samples needed
    mincons = [5, 0.2 / $time_slice_secs].max.to_i

    # keep only these batches, that are notes and played long enough
    lasting = Array.new
    batched.each do |batch|
      lasting << [batch[0], batch[-1][0] - batch[0][0]].flatten if batch[0][1] && batch.length > mincons
    end

    puts "\n\nHoles found at secs:"
    puts
    # construct this alongside and use it later
    ts_with_holes_durations = Array.new
    line = '  '
    line_len = 2
    lasting.each_with_index do |thl, _idx| # thl = timestamp, hole, length
      sketch_du = " %s#{thl[1]} %s(#{'%.1f' % thl[2]})  %s"
      field_du = sketch_du % ["\e[0m\e[32m", "\e[0m\e[2m", "\e[0m"]
      ts_with_holes_durations << [thl[0], field_du]

      sketch_ts = " %s#{'%3.1f' % thl[0]}:%s #{thl[1]}  %s"
      field_ts = sketch_ts % ["\e[0m\e[2m", "\e[0m\e[32m", "\e[0m"]
      field_ts_len = (sketch_ts % ['', '', '']).length
      if line_len + field_ts_len > $term_width - 2
        puts line
        line = '  ' + field_ts
        line_len = 2 + field_ts_len
      else
        line += field_ts
        line_len += field_ts_len
      end
    end
    puts line

    # if necessary we have changed our key to match the lick
    print "\nPlaying \e[2m(as recorded, for a #{$key}-harp)\e[0m:"
    Players::play_recording_and_handle_kb to_play, ts_with_holes_durations
    puts "\n\n\n"
  end

  def tool_translate to_handle
    err "Tool 'translate' does not accept arguments (because of expected problems with shell-quoting); rather enter some holes when prompted" if to_handle.length > 0

    notations = { parens: { desc: ['Blow is 1, draw is (2), bends are not known (yet)'],
                            example: '(1)  2  (2)  ?  3  ?  ?  (2)' },
                  harpwise: { desc: ['The standard notation of harpwise (richter); blow is +1,',
                                     'draw is -2, bends are -1/, -2//, +10/.  All other notations',
                                     'will betranslated into this one.'],
                              example: '-1  +2  -2  -3/  +3  -3/  -3//  -2' },
                  quotes_pm: { desc: ["Blow is 1 or +1, draw is -2, bends are -1', -2\", -3\"', -3'\"",
                                      'this notation is e.g. used by harmonica.com'],
                               example: "-1  +2  -2  -3'  3  -3'  -3\"  -2" },
                  quotes_bd: { desc: ["Draw has 'd' appended, blow nothing, quotes for bends;",
                                      'this notation is used e.g. by Jason Ricci or Ronnie Shellist'],
                               example: "2d  3'  3d  2  3'  3d  4d  4  3d  2d" },
                  notes: { desc: ['Just the notes rather than any harmonica-specific notation;',
                                  "you may also try 'harpwise print' for this, as it will give",
                                  'much more info.'],
                           example: 'd4  e4  g4  as4  g4  as4  a4  g4' } }

    puts
    puts "These harmonica notations are known \e[2m(example is from the 'St-Luis Blues'):\e[0m"
    notations.each do |nname, nota|
      puts
      puts "  \e[32m#{nname}:\e[0m  \e[2m#{nota[:desc][0]}"
      nota[:desc][1..-1].each {|d| puts "      #{d}"}
      puts "    \e[2mExample:  \e[2m#{nota[:example]}\e[0m"
    end
    puts
    puts 'Please enter one or many lines of harmonica notation; harpwise will pick'
    puts 'the notation, that matches best and will translate the given holes'
    puts 'into its own standard notation (richter).'
    puts
    puts 'Please note: To allow multi-line input, this will keep reading until'
    puts 'you finish your input with two empty lines, i.e. hit RETURN twice.'
    puts

    eiar = 0  ## empties in a row
    first_round = true
    nl_after_holes = []
    foreigns = []

    # loop as long as there is input
    begin

      # If user pastes a multi-line input all at once, we dont want to print too many prompts.

      # Remark: we cannot coalasce the two select-statements below, because during sleep, new
      # input might arrive (which is the purpose of this sleep)
      #
      # Terminal-driver normally processes all input until RETURN is hit; so select below will
      # return false on the last line of several pasted lines, if it is not ending with
      # newline

      sleep 0.1 unless IO.select([STDIN], nil, nil, 0)

      unless IO.select([STDIN], nil, nil, 0)
        # We seem to have no input; but on pasting we might have an incomplete line without
        # newline. So we need to check more thoroughly.

        # return input on every char, no wait
        system('stty -echo -icanon min 1 time 0')
        # change in terminal processing affects not only gets, but select too; so the line
        # below will also sense, if there is any input at all, even input not ending with
        # newline
        if IO.select([STDIN], nil, nil, 0)
        # Cursor still at end of line after incomplete input; it should be clear for the
        # user, that he needs to press RETURN
        elsif first_round
          print 'Your input:  '
        elsif eiar == 0
          print "\e[2mYour input (cont.):  \e[0m"
        elsif eiar == 1
          print "\e[2mYour input (empty to finish):  \e[0m"
        end
        # back to normal line-discipline
        system('stty sane')
      end

      fgn = gets.chomp.strip

      # allow continuation lines ending with \; ignore it though
      fgn[-1] = '' if fgn[-1] == '\\'
      eiar = if fgn == ''
               eiar + 1
             else
               0
             end

      foreigns.append(*fgn.split)
      nl_after_holes << foreigns.length if fgn != ''

      first_round = false

    end while eiar < 2
    puts

    if foreigns.length == 0
      puts 'No input provided.'
      puts
      exit
    end

    translations = {}
    # Try all notations
    notations.keys.each do |nname|
      translations[nname] = []
      foreigns.each do |frgn|
        # If a translation cannot translate a hole, it needs to return false (as opposed to
        # returning e.g. the untranslateable hole). This is important for the case of passing
        # holes, that are part of notation harpwise.
        translations[nname] << send("tool_translate_notation_#{nname}", frgn)
      end
    end

    # Count number of translated holes for each notation
    counts = translations.map {|nm, hls| [nm, hls.select {|h| h}.length]}.to_h
    mx = counts.values.max
    if mx == 0
      puts "None of the available notations could match  \e[1many\e[0m  hole from your input!"
      puts
      exit
    end

    # Collect translations which translate the maximum number of holes, i.e. which are best
    best = counts.keys.group_by {|nname| counts[nname]}[mx]
    # But although the translate the same (i.e. maximum) number of holes, their translations
    # can still be different
    best_trs = best.group_by {|nname| translations[nname]}.invert

    # Report how well the notations dd
    print 'You input '
    if best.length == 1
      if mx == foreigns.length
        print 'is fully covered by one notation'
      else
        print "is covered best (#{mx} of #{foreigns.length} holes) by one notation"
      end
    elsif mx == foreigns.length
      print "is fully covered by #{best.length} notations"
    else
      print "is covered best (#{mx} of #{foreigns.length} holes) by #{best.length} notations"
    end
    puts " (see below)\nand translates into harpwise-richter as:"
    puts


    # Actually output results
    nl_after_holes.pop
    best_trs.each do |trs, hls|
      print "  \e[32m#{trs.join(',')}:\e[0m"
      print "\n  " if nl_after_holes.length > 0
      hls.each_with_index do |hl, idx|
        print '  '
        if hl
          print "\e[0m#{hl}"
        else
          print "\e[2m#{foreigns[idx]}"
        end
        idx += 1
        print "\n  " if nl_after_holes.include?(idx)
      end
      puts "\e[0m"
    end
    puts
    puts ", where holes that could not be translated are \e[2mdim.\e[0m" if mx != foreigns.length
    puts
  end

  def tool_translate_notation_parens hole
    if md = hole.match(/^(\d+)$/)
      "+#{md[1]}"
    elsif md = hole.match(/^\((\d+)\)$/)
      "-#{md[1]}"
    elsif hole == '123'
      '+123'
    elsif hole == '(123)'
      '[-123]'
    else
      false
    end
  end

  def tool_translate_notation_quotes_bd hole
    sign = { 'b' => '+', 'd' => '-' }

    # try normal ascii-quotes (single and double) first
    if md = hole.match(/^(\d+)(b|d)$/)
      return sign[md[2]] + md[1]
    elsif md = hole.match(/^(\d+)(b|d)"'$/) || hole.match(/^(\d+)(b|d)'"$/)
      return sign[md[2]] + md[1] + '///'
    elsif md = hole.match(/^(\d+)(b|d)"$/)
      return sign[md[2]] + md[1] + '//'
    elsif md = hole.match(/^(\d+)(b|d)'$/)
      return sign[md[2]] + md[1] + '/'
    end

    # Right quotes as used by harmonica.com or Ronnie Shellist
    if md = hole.match(/^(\d+)(b|d)\u201D\u2019$/) || hole.match(/^(\d+)(b|d)\u2019\u201D$/)
      return sign[md[2]] + md[1] + '///'
    elsif md = hole.match(/^(\d+)(b|d)\u201D$/) || hole.match(/^(\d+)(b|d)\u2019\u2019$/)
      return sign[md[2]] + md[1] + '//'
    elsif md = hole.match(/^(\d+)(b|d)\u2019$/)
      return sign[md[2]] + md[1] + '/'
    end

    false
  end

  def tool_translate_notation_harpwise hole
    if $harp_holes.include?(hole)
      hole
    elsif hole.match(/^\(.*\)$/) || hole.match(/^\[.*\]$/)
      hole
    else
      false
    end
  end

  def tool_translate_notation_quotes_pm hole
    # try normal ascii-quotes (single and double) first
    if md = hole.match(/^(-|\+)?(\d+)"'$/) || hole.match(/^(-|\+)?(\d+)'"$/)
      return (md[1] || '+') + "#{md[2]}///"
    elsif md = hole.match(/^(-|\+)?(\d+)"$/) || hole.match(/^(-|\+)?(\d+)''$/)
      return (md[1] || '+') + "#{md[2]}//"
    elsif md = hole.match(/^(-|\+)?(\d+)'$/)
      return (md[1] || '+') + "#{md[2]}/"
    end

    # Right quotes as used by harmonica.com or Ronnie Shellist; find them e.g. with
    # ruby -e 'puts "x".ord.to_s(16)'
    # \u2019 = Right Single Quotation Mark
    # \u201D = Right Double Quotation Mark

    if md = hole.match(/^(-|\+)?(\d+)\u201D\u2019$/) || hole.match(/^(-|\+)?(\d+)\u2019\u201D$/)
      return (md[1] || '+') + "#{md[2]}///"
    elsif md = hole.match(/^(-|\+)?(\d+)\u201D$/) || hole.match(/^(-|\+)?(\d+)\u2019\u2019$/)
      return (md[1] || '+') + "#{md[2]}//"
    elsif md = hole.match(/^(-|\+)?(\d+)\u2019$/)
      return (md[1] || '+') + "#{md[2]}/"
    end

    # no quotes at all
    if md = hole.match(/^(-|\+)?(\d+)$/)
      return (md[1] || '+') + "#{md[2]}"
    end

    # chords
    if hole == '-123'
      '[-123]'
    elsif hole == '123'
      '[+123]'
    else
      false
    end
  end

  def tool_translate_notation_notes hole
    $note2hole[hole] || false
  end

  def tool_notes to_handle
    err "Tool 'notes' needs a key as an additional argument" if to_handle.length != 1
    harp_key = to_handle[0].downcase
    err "Key   #{to_handle[0]}   is unknown among keys  #{$conf[:all_keys].join('  ')}" unless $conf[:all_keys].include?(harp_key)

    puts
    puts "Notes of major scale \e[2m(with semi diffs and \e[0m\e[32mf\e[0m\e[2mifth)\e[0m"
    [-7, 0].each do |offset|
      ssemi = Theory::note2semi(harp_key + '4') + offset
      puts "Starting at \e[32m#{Theory::semi2note(ssemi)[0...-1]}\e[0m:"
      puts
      print '  '
      notes = $maj_sc_st_abs.map {|dsemi| Theory::semi2note(ssemi + dsemi)}.map {|n| n[0...-1]}
      notes.each_with_index do |n, idx|
        print "\e[32m" if [0, 4].include?(idx)
        print n + "\e[0m   "
      end
      puts

      diffs = $maj_sc_st_diff.clone
      print "\e[2m  "
      notes.each do |n|
        print ' ' * n.length
        print ' '
        print diffs.shift
        print ' '
      end
      puts "\e[0m"
      puts
    end
    puts
  end

  def tool_diag1
    puts "\n\n"
    Text::puts_underlined 'Record and replay sound'

    txt = <<~end_of_intro
      Harpwise uses the excellent program sox (aka rec, aka play) for
      audio recording and replay.
      Normally sox works just great but it relies on correct configuration
      of your sound system and on correct settings and operation of your
      sound hardware.

      Therefore, this assistant will invoke sox (or rec or play, both are
      links to sox) in a typical way, giving you a chance to:

        - Verify that sox (and therefore harpwise) can record and play
          sounds in good quality
        - Easily spot any warnings or errors, that might appear

    end_of_intro

    txt.lines.each do |l|
      print l
      sleep 0.01
    end

    FileUtils.rm $diag_wav if File.exist?($diag_wav)
    print "\e[?25l"  ## hide cursor

    puts
    Text::puts_underlined 'Record'
    see_sox = "\e[34m===== %s of output of sox/%s =====\e[0m"
    rec_time = 10
    cmd_rec = "sox -d -r #{$conf[:sample_rate]} #{$diag_wav}"
    cmd_rec += ' trim 0 2' if $testing

    txt = <<~end_of_intro_rec
      This will invoke:

        #{cmd_rec}

      to record any sound from your microphone.
      The recording will be stopped after #{rec_time} seconds.

      Your part is:

        - Make some sound, that can be recorded, e.g. count up:
            one -- two -- three -- four -- five ...

        - Watch the dynamic level display of sox/rec and check, that it moves in
          sync  (i.e. without delay) with your counting

        - Look out for any extra output e.g. WARNINGS or ERRORS that may appear

    end_of_intro_rec

    txt.lines.each do |l|
      print l
      sleep 0.01
    end

    puts "Start making sound and press \e[32many key\e[0m to start: "
    Interact::drain_chars
    Interact::one_char
    puts "\n\e[32mRecording started for #{rec_time} secs.\e[0m\n\n"
    puts see_sox % %w[START rec]
    rec_pid = Process.spawn cmd_rec
    ts_start = Time.now.to_f
    sleep rec_time
    puts
    puts
    Process.kill('HUP', rec_pid)
    Process.wait(rec_pid)
    elapsed = (Time.now.to_f - ts_start).round(2)
    puts see_sox % %w[END rec]
    puts "\e[0m\e[K\nDone."

    recorded = Sound::sox_query($diag_wav, 'Length').to_f
    puts
    puts 'Timestamps:'
    puts "       Secs elapsed: %6.2f       \e[2mElapsed and recorded may differ by up to one sec\e[0m" % elapsed
    puts "           recorded: %6.2f       \e[2m  due to startup-time of sox-process\e[0m" % recorded
    puts "       diff between: %6.2f       \e[2mShould be less than one and not negative\e[0m" % (elapsed - recorded )
    puts
    puts
    sleep 1
    Text::puts_underlined 'Replay'
    cmd_play = if $testing
                 "play -v 0 #{$diag_wav}"
               else
                 "play #{$diag_wav}"
               end

    txt = <<~end_of_intro_play
      This will invoke:

        #{cmd_play}

      to replay the sound, that has just been recorded.

      You part is:

        - Listen and check that you hear, what has been recorded
        - Listen for initial cracks, distortion or overall poor audio quality
        - Look out for any extra output e.g. WARNINGS or ERRORS that may appear

    end_of_intro_play

    txt.lines.each do |l|
      print l
      sleep 0.01
    end

    puts "Press \e[32many key\e[0m to start: "
    Interact::drain_chars
    Interact::one_char
    print "\n\e[32mReplay started, #{rec_time} secs expected.\e[0m\n\n"
    puts see_sox % %w[START play]
    rec_pid = Process.spawn cmd_play
    Process.wait(rec_pid)
    puts
    puts see_sox % %w[END play]
    puts "\e[0m\e[K\nDone.\n\n"

    txt = <<~end_of_outro

      Diagnosis done.

      You may also want to try the other diag-tools:

        diag2: test mp3-playback
        diag3: check frequency recognition

      and, if there have been problems:

        \e[32mdiag-hints\e[0m: some proven suggestion on how to fix common problems

    end_of_outro

    txt.lines.each do |l|
      print l
      sleep 0.01
    end
  end

  def tool_diag2
    cmd_play = if $testing
                 "play -v 0 #{$dirs[:install]}/recordings/wade.mp3"
               else
                 "play #{$dirs[:install]}/recordings/wade.mp3"
               end

    puts "\n\n"
    Text::puts_underlined 'Playing an mp3'

    txt = <<~end_of_intro
      Hapwise uses sox to play mp3-files, e.g. the licks that come with harpwise
      or that you have collected.

      Therefore this test will try to play an mp3 like this:

        #{cmd_play}

      Your part is:

        - Listen if the mp3 is played at all and in good quality.

    end_of_intro

    txt.lines.each do |l|
      print l
      sleep 0.01
    end

    print "\e[?25l"  ## hide cursor

    puts "Press \e[32many key\e[0m to start: "
    Interact::drain_chars
    Interact::one_char
    puts "\n\e[32mPlay started.\e[0m\n\n"
    see_sox = "\e[34m===== %s of output of sox/%s =====\e[0m"
    puts see_sox % %w[START play]
    system(cmd_play)
    puts see_sox % %w[END play]

    puts <<~end_of_outro

      Diagnosis done.

      If there have been any problems, try:

        \e[32mdiag-hints\e[0m for some proven suggestion on how to fix common problems.

    end_of_outro
  end

  def tool_diag3
    cmd_aub = Sound::get_pipeline_cmd(:sox, '-d')

    puts "\n\n"
    Text::puts_underlined 'Testing the frequency recognition'

    txt = <<~end_of_intro
      Please note: This tests requires sound recording to work properly;
      you may want to test this first with:    harpwise tools diag1
      and then come back here.


      Harpwise uses the program aubiopitch to convert the audio (which is
      recorded by sox) into a series of frequency-values; all in real time.

      Both programs are connected in a pipeline like this:

        #{cmd_aub}

      this pipeline emits a stream of timestamps + frequencies, which in
      turn will be read and displayed by harpwise.

      The test will start the pipeline above and print its results for
      10 seconds; the first 10 lines will also be captured and printed again
      after termination so that you may inspect them for errors.

      Please note, that a few error-messages are okay, as long as after
      that the stream of timestamps + frequencies sets in.

      Your part is:

        - Make some sound, e.g. play your harmonica; also play lower and
          higher to see if the printed frequencies change accordingly

        - After the pipeline has been terminated, scan the re-printed output
          for unexpected errors

    end_of_intro

    txt.lines.each do |l|
      print l
      sleep 0.01
    end
    print "\e[?25l"  ## hide cursor

    puts
    Text::puts_underlined 'Converting sound to frequencies'
    aub_time = 10

    puts "Start making sound and press \e[32many key\e[0m to start: "
    Interact::drain_chars
    Interact::one_char
    puts "\n\e[32mFrequency pipeline started for #{aub_time} secs.\e[0m\n\n"
    puts "\e[34m===== START of output of sox + aubiopitch =====\e[0m"
    puts

    #
    # Remark: The code below is deliberately similar to the one in sox_to_aubiopitch_to_queue,
    # see there too for some explanations
    #
    _, ppl_out_err, wait_thr = Open3.popen2e(cmd_aub)
    # cmd may need some time to terminate in the case of startup problems
    sleep 0.2
    err 'Command terminated unexpectedly, please see errors above' if !wait_thr.alive? && !IO.select([ppl_out_err], nil, nil, 2)
    line = nil
    lines = []
    no_gets = 0
    started = Time.now
    loop do
      # gets (below) might block, so guard it by timeout
      begin
        Timeout.timeout(10) do
          # gets might return nil for unknown reasons (e.g. in an unpatched homebrew-setup)
          until (line = ppl_out_err.gets)
            sleep 0.5
            no_gets += 1
            err '10 times no output from command' if no_gets > 10
          end
          line.chomp!
          puts line
        end
      rescue Timeout::Error
        err 'No output from comand'
      end  # check for timeout in gets

      sleep 0.02 if $testing
      lines << line if lines.length < 10

      break if Time.now - started > 10
    end

    txt = <<~end_of_outro

      \e[0mPipeline done.

      Have timestamps + frequencies been printed above ?
      Did they vary according to the pitch of your sounds ?

      When when there was no sound, did the frequency actually read  0.000  ?
      Otherwise you microphone's amplification might be set too high
      or your environment might be too noisy.

      Here are the first 10 lines repeated for inspection:\e[2m

    end_of_outro

    txt.lines.each do |l|
      print l
      sleep 0.01
    end

    lines.each {|l| puts l}
    puts
    puts "\e[0mSome initial warnings or errors are okay, as long as they are\nfollowed by the expected data."
    puts
    puts "\e[0mThe expected data would be a stream of lines with two numbers each,\njust like this (e.g.):  3.328000 159.699326"

    puts <<~end_of_outro

      Diagnosis done.

      If there have been any problems, try:

        \e[32mdiag-hints\e[0m for some proven suggestion on how to fix common problems.

    end_of_outro

    Process.kill('KILL', wait_thr.pid) if wait_thr.alive?
  end

  def tool_diag_hints
    puts "\n\n"
    Text::puts_underlined 'Some hints on troubleshooting '

    txt = <<~end_of_intro

      These hints can help to solve problems, that have come up during
      the use of any of the diagnosis-tools (e.g. harpwise tools diag).

      In some cases such problems can be solved easily by adjusting the
      settings of your sound system. E.g. the recording level might be
      set too low or the wrong audio-device might be selected.

      However, if you saw error messages in the output of sox, or heard
      distortions or a noticable delay in recording, the problem might
      rather be with the configuration of your audio system and/or sox.

      For these cases, there is a collection of technical hints, that have
      been proven useful.

    end_of_intro

    txt.lines.each do |l|
      print l
      sleep 0.01
    end

    puts "Press \e[32many key\e[0m to read them with less; \e[32mm\e[0m to use more; \e[32mc\e[0m for simple cat:"
    Interact::drain_chars
    char = Interact::one_char

    gfile = "#{$dirs[:install]}/resources/diag_hints.txt"
    if char == 'm'
      puts "\npaging  #{gfile}  with more ... "
      sleep 0.5
      system("more #{gfile}")
      puts 'Done.'
      puts
    elsif char == 'c'
      puts "\n\e[32mSome hints\n----------\e[0m\n"
      audio_guide = ERB.new(IO.read(gfile)).result(binding).lines
      audio_guide.pop while audio_guide[-1].strip.empty?
      audio_guide.each do |l|
        print l
        sleep 0.01
      end
      puts "\n\e[2mEnd of hints.\e[0m\n\n"
    else
      puts "\npaging  #{gfile}  with less ... "
      sleep 0.5
      system("less #{gfile}")
      puts 'Done.'
      puts
    end
  end

  def tool_utils
    lines = ERB.new(IO.read("#{$dirs[:install]}/utils/README.org")).result(binding).lines
    summaries = Hash.new
    head = nil
    first_para = []
    puts
    state = :before_head
    lines.each_with_index do |line, idx|
      next if line.strip[0] == '#'

      if state == :in_first_para && line.strip.length == 0
        state = :after_first_para
        summaries[head] = first_para
      end
      state = :in_first_para if state == :after_head && line.strip.length > 0
      first_para << line if state == :in_first_para
      if line =~ /^\*/
        print "\e[32m"
        state = :after_head
        first_para = []
        head = line
      end
      print line
      print "\e[0m"
      sleep 0.02 if idx < 10
    end
    puts
    puts
    sleep 0.2
    puts "\e[0mSummary:\e[0m"
    puts
    summaries.each do |head, lines|
      print "\e[32m#{head}\e[0m"
      print lines.join
      puts
    end
    puts
    puts "Find these utilities in:   #{$dirs[:install]}/utils"
    puts
  end

  def tool_edit_lick to_handle
    lno = nil
    case to_handle.length
    when 0
    # do nothing
    when 1
      amongs = %i[lick lick_prog]
      $all_licks, $licks, $all_lick_progs = Licks::read_licks
      what = Util::recognize_among(to_handle[0], amongs)
      unless what
        summary = Util::print_amongs(amongs, highlight: to_handle[0])
        err(($resources[:err_among] % ['harpwise tools edit-licks',
                                       summary[:types][:count],
                                       summary[:highlight][:color],
                                       to_handle[0]]) +
            summary[:highlight][:explain])
      end
      # having the name, we still dont know if it is a lick or a lick-progression
      lno = $all_licks.find {|lk| lk[:name] == to_handle[0]}.then {|lk| lk && lk[:lno]} ||
            $all_lick_progs.find {|lp| lp[1][:name] == to_handle[0]}.then {|lp| lp && lp[1][:lno]} ||
            err("Internal error: could not figure out line-number for '#{to_handle[0]}' in #{$lick_file}")
    else
      err "'harpwise tools edit-licks' only accepts zero or one arguments, but not #{to_handle.length}: #{to_handle}"
    end
    tool_edit_file $lick_file, to_handle, lno: lno
  end

  def tool_edit_jam to_handle
    err("'harpwise tools edit-jam' only requires a single (but not #{to_handle.length}) arguments : #{to_handle}") unless to_handle.length == 1
    unless $jamming_rel2abs[to_handle[0]]
      puts
      puts 'Known jams:'
      Text::print_in_columns($jamming_rel2abs.keys, pad: :tabs)
      err("Given jam name '#{to_handle[0]}' is unknown, see above for choices.")
    end
    tool_edit_file($jamming_rel2abs[to_handle[0]])
  end

  def tool_all_intervals hons
    err 'Need one hole or note as an argument' if hons.length != 1
    _, st = ModePlay::hole_or_note_or_semi(hons[0], false)
    other = $hole2note[hons[0]] || $note2hole[hons[0]] || 'not a hole of harp'
    puts
    puts "Adding and subtracting all known intervals from argument #{hons[0]} (#{other}):"
    puts
    ml_i = $intervals.values.map {|v| v[0].length}.max
    ml_h = $harp_holes.map {|h| h.length}.max
    puts "\e[2m   " + 'Inter'.rjust(ml_i) + '   hole'.ljust(ml_h) + "   note\e[0m"
    $intervals.keys.each do |dsemi|
      puts "  #{$intervals[dsemi][0].rjust(ml_i)}:   #{($semi2hole[st + dsemi] || ' - ').ljust(ml_h)}   #{Theory::semi2note(st + dsemi)}"
    end
    puts
  end

  def tool_search_chords chords

    # Remark: we speak of "bare notes" and "chords"; and they look identical (e.g. "g") but
    # are conceptually different, of course
    
    chords.map!(&:downcase)
    chords.each {|ch| err "Given argument '#{ch}' is not among known keys (#{$conf[:all_keys].join(',')}) and can therefore be no major chord" unless $conf[:all_keys].include?(ch)}

    puts
    sets = ['blow-chord', 'draw-chord']
    # count matches
    full_match_cnt = 0
    key2chord_wanted_and_set = Hash.new {|h,k| h[k] = Array.new}

    # When invoked with arguments e.g. f,g the structure will be:
    #   {["b", "d", "g"]=>"g", ["c", "e", "g"]=>"c"}
    notes2chord_wanted  = chords.map do |chord|
      [[1,3,5].map do |skip|
         Theory::semi2note(Theory::note2semi(chord + '4') + $maj_sc_st_abs[skip - 1]).gsub(/\d+/,'')
       end.sort, chord]
    end.sort.to_h

    # Go through all known harp keys
    $all_harp_keys.each do |key|

      # Change key
      
      $key = key
      Cfg::set_global_vars_late
      Cfg::set_global_musical_vars shortcut_licks: true

      # Construct, what we want
      
      # For key of g (e.g.), the structure will be
      #   {["b", "d", "g"]=>"blow-chord", ["a", "d", "fs"]=>"draw-chord"}
      notes2set_this_key = sets.map do |set|
        [$named_hole_sets[set].map do |hole|
           $hole2note[hole].gsub(/\d+/,'')
         end.sort, set]
      end.to_h

      # Collect matches between wanted and per-key available

      # Will be (e.g.)
      #   {"g"=>"draw-chord", "c"=>"blow-chord"}
      chord_wanted2set = Hash.new
      # Both loops have arrays as loop vars
      notes2chord_wanted.keys.each do |n2cw|
        notes2set_this_key.keys.each do |n2sn|
          # compare arrays of (bare) notes
          if n2cw == n2sn
            # store match as k,v for reporting; but stored content will be forgotten on next
            # musical key
            chord_wanted2set[notes2chord_wanted[n2cw]] = notes2set_this_key[n2sn]
            # collect matches over different keys
            key2chord_wanted_and_set[key] << [notes2chord_wanted[n2cw], notes2set_this_key[n2sn]]
          end
        end
      end
      
      # check if we have matched all
      if chord_wanted2set.length == notes2chord_wanted.length
        puts "Keys that match all requested chords:\n\n" if full_match_cnt == 0
        puts "\e[0m  Key   \e[32m#{$key.capitalize}\e[0m:"
        chord_wanted2set.each do |chord, set|
          puts "    \e[2mChord   \e[0m#{chord.capitalize}\e[2m   as hole set   #{set}"
        end
        full_match_cnt += 1
      end

    end  ## $all_harp_keys.each

    print "\e[0m"
    if full_match_cnt == 0
      puts "\e[1mNO KEY\e[0m has all wanted chords   \e[34m#{chords.map(&:capitalize).join(', ')}\e[0m   with each chord\nbeeing any of the hole sets    \e[34m#{sets.join(', ')}\e[0m"

      puts
      puts "However, these are the keys, that match MOST of the wanted chords:"
      puts
      max_cnt = key2chord_wanted_and_set.values.map {|x| x.length}.max
      key2chord_wanted_and_set.each do |key, cw_s|
        next if cw_s.length != max_cnt
        puts "\e[0m  Key   \e[32m#{key.capitalize}\e[0m:"
        cw_s.each do |chord, set|
          puts "    \e[2mChord   \e[0m#{chord.capitalize}\e[2m   as hole set   #{set}"
        end
      end
    end
    puts
    puts "\e[2mHole sets are:"
    sets.each do |set|
      puts "  #{set}:  #{$named_hole_sets[set].join(', ')}"
    end
    print "\e[0m"
    puts
  end
end
