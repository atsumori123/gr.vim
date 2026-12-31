let s:save_cpo = &cpoptions
set cpoptions&vim

let s:menu = []
let s:m_id = ""
let s:match_id = 0
let s:match_winid = 0

"-------------------------------------------------------
" gr用のハイライトグループを定義
"-------------------------------------------------------
if !has('nvim')
	if empty(prop_type_get('gr'))
		call prop_type_add('gr', {'highlight': 'Identifier'})
	endif
endif

"-------------------------------------------------------
" msg
"-------------------------------------------------------
function! s:msg(hl, msg) abort
	execute 'echohl ' . a:hl | echo a:msg | echohl None
endfunction

"-------------------------------------------------------
" is_action
"-------------------------------------------------------
function! s:is_action() abort
	return s:m_id
endfunction

"-------------------------------------------------------
" str2dic
"-------------------------------------------------------
function! s:str2dic(a, b) abort
	return {'text': a:a . a:b, 'props': [#{col: 1, length: len(a:a), type: 'gr'}]}
endfunction

"-------------------------------------------------------
" get_item
"-------------------------------------------------------
function! s:get_item(key) abort
	return get(s:gr, a:key, -1)
endfunction

"-------------------------------------------------------
" max_len
"-------------------------------------------------------
function! s:max_len(list) abort
	return max(map(copy(a:list), 'len(v:val)'))
endfunction

"-------------------------------------------------------
" toggle_cursor
"-------------------------------------------------------
function! s:toggle_cursor(on) abort
	if !has('nvim')
		return
	endif

	if a:on == v:true
		if exists('s:save_guicursor')
			execute 'set guicursor=' . s:save_guicursor |
			call nvim_set_hl(0, 'Cursor', s:save_cursor_highlight) |
		endif
	else
		if !exists('s:save_guicursor')
			let s:save_guicursor = &guicursor
			let s:save_cursor_highlight = nvim_get_hl(0, {'name': 'Cursor', 'link': v:true})
		endif

		" カーソルボックスを消す。すべてのモード (a) でカーソル文字を非表示
		" （ブロックのブレンド率を100にして透明化）にする
		set guicursor=a:Cursor/lCursor-blinkon0
		highlight Cursor blend=100
	endif
endfunction

"---------------------------------------------------------------
" input
"---------------------------------------------------------------
function! s:input(prompt, ...)
	call s:toggle_cursor(v:true)

	let text = get(a:000, 0, "")
	let completion = get(a:000, 1, "none")

	let ret = completion == "none" ? input(a:prompt, text) : input(a:prompt, text, completion)
	echo "\r" | echo ""

	call s:toggle_cursor(v:false)

	return ret
endfunction

"-------------------------------------------------------
" make_menu
"-------------------------------------------------------
function! s:make_menu() abort
	let menu = []

	" 検索パターン
	call add(menu, ['s. ', s:gr.p.value])

	" 検索開始ディレクトリ
	call add(menu, ['d. ', s:gr.d.value])

	" 検索フィルタ
	call add(menu, ['f. ', s:gr.f.value])

	" 区切り
	call add(menu, ['', ''])

	" 単語検索
	call add(menu, [printf("%-15s", 'w. Word'), gr#is_opt('w') ? "*" : ""])

	" 大文字/小文字
	call add(menu, [printf("%-15s", 'i. Ignorecase'), gr#is_opt('i') ? "*" : ""])

	" 検索パターンのハイライト
	call add(menu, [printf("%-15s", 'h. Highlight'), gr#is_opt('h') ? "*" : ""])

	" エンコード(rgのみ)
	if g:gr_grepprg ==# 'rip grep'
		call add(menu, [printf("%-15s", '1. Encoding'), gr#is_opt('e') ? "*" : ""])
	endif

	return menu
endfunction

"-------------------------------------------------------
" set_keymap_nvim
"-------------------------------------------------------
function! s:set_keymap_nvim() abort
	let in_key  = ['G', 'g', 's', 'd', 'f', 'w', 'i', 'h', '1', 'l', 'e', 'q', '<CR>',' <ESC>']
	let out_key = ['G', 'g', 's', 'd', 'f', 'w', 'i', 'h', '1', 'l', 'e', 'q', 'l',   'q']

	for i in range(len(in_key))
		execute 'nnoremap <buffer> <silent> <nowait> ' . in_key[i] . ' :<C-u>call <SID>popup_filter(0, ' . string(out_key[i]) . ')<CR>'
	endfor
endfunction

"-------------------------------------------------------
" open_popup
"-------------------------------------------------------
function! s:open_popup() abort
	let s:m_id = "m"

	if has('nvim')
		let s:menu = map(s:make_menu(), '" " . v:val[0] . v:val[1]')

		" スクラッチバッファの作成
		let bufnr = nvim_create_buf(v:false, v:true)

		" テキストの流し込み
		call nvim_buf_set_lines(bufnr, 0, -1, v:false,  s:menu)

		let opts = {
					\ 'title'	: printf(" G. %s ", g:gr_grepprg),
					\ 'relative': 'cursor',
					\ 'row'		: 1,
					\ 'col'		: 0,
					\ 'width'	: <SID>max_len(s:menu) + 2,
					\ 'height'	: len(s:menu),
					\ 'style'	: 'minimal',
					\ 'border'	: 'rounded'
					\ }
		let _ = nvim_open_win(bufnr, v:true, opts)

		" 変更禁止
		setlocal nomodifiable

		" キーマップを設定
		call s:set_keymap_nvim()

		syntax match gr_item /
					\^\ s\.
					\\|^\ d\.
					\\|^\ f\.
					\\|^\ w\.\ Word
					\\|^\ i\.\ Ignorecase
					\\|^\ h\.\ Highlight
					\\|^\ 1\.\ Encoding
					\/
		highlight! def link gr_item Identifier

		setlocal bufhidden=wipe
		setlocal noswapfile
		setlocal nowrap

		" カーソル行の背景色を変えて行全体で選択しているように見せる
		highlight FloatCursorLine guibg=#5B6389 ctermbg=DarkBlue
		call nvim_win_set_option(0, 'cursorline', v:true)
		call nvim_win_set_option(0, 'winhighlight', 'CursorLine:FloatCursorLine')

		" カーソルを消す
		call s:toggle_cursor(v:false)

		" フォーカスが外れたらフォーカスの形状を戻して
		" フローティングウィンドウを閉じる(winid=0(現在のウィンドウ), force=1)
		autocmd WinLeave <buffer> ++once
					\ call s:toggle_cursor(v:true) |
					\ execute 'nohlsearch' |
					\ call nvim_win_close(0, 1)

	else
		let s:menu = map(s:make_menu(), 's:str2dic(v:val[0], v:val[1])')

		let opts = {
				\ 'border'		: [1,1,1,1],
				\ 'borderchars'	: has('unix') ? [] : ['─','│','─','│','┌','┐','┘','└'],
				\ 'padding'		: [1,2,1,2],
				\ 'minwidth'	: 50,
				\ 'minheight'	: len(s:menu),
				\ 'cursorline'	: 1,
				\ 'mapping'		: v:false,
				\ 'title'		: printf(" G. %s ", g:gr_grepprg),
				\ 'filter'		: function('s:popup_filter'),
				\ 'callback'	: function('s:popup_callback'),
				\ 'filtermode'	: 'n',
				\ 'zindex'		: 1
				\ }

		let _ = popup_menu(s:menu, opts)
	endif
endfunction

"-------------------------------------------------------
" rerender_main
"-------------------------------------------------------
function! s:rerender_main(winid, cursor_pos) abort
	let s:m_id = "m"

	if has('nvim')
		" メニューを作成
		let s:menu = map(s:make_menu(), '" " . v:val[0] . v:val[1]')

		" 変更許可
		setlocal modifiable

		" タイトル、メニューの更新とウィンドウの高さを再設定
		call nvim_win_set_config(a:winid, {
					\ 'title'  : printf(" G. %s ", g:gr_grepprg),
					\ 'height' : len(s:menu),
					\ 'width'  : <SID>max_len(s:menu) + 2,
					\ })
		call nvim_buf_set_text(a:winid, 0, 0, -1, -1, s:menu)

		" カーソルを指定のポジションに設定
		call nvim_win_set_cursor(a:winid, [a:cursor_pos, 0])

		" 変更禁止
		setlocal nomodifiable
	else
		" メニューを作成
		let s:menu = map(s:make_menu(), 's:str2dic(v:val[0], v:val[1])')

		" タイトル、メニューの更新とウィンドウの高さを再設定
		call popup_settext(a:winid, s:menu)
		call popup_setoptions(a:winid, {'title' : printf(" g. %s ", g:gr_grepprg)})
		call popup_move(a:winid, {'minheight' : len(s:menu)})

		" カーソルを指定のポジションに設定
		call win_execute(a:winid, printf("call cursor(%d, 1)", a:cursor_pos))
	endif
endfunction

"-------------------------------------------------------
" rerender_line
"-------------------------------------------------------
function! s:rerender_line(winid, item) abort
	let no	  = a:item.no - 1
	let len	  = a:item.no <= 4 ? 2 : 14
	let value = type(a:item.value) == v:t_number ? (a:item.value == 1 ? "*" : " ") : a:item.value 

	" メニューを更新
	if has('nvim')
		setlocal modifiable
		let s:menu[no] = s:menu[no][:len] . value
		call nvim_buf_set_text(a:winid, no, len + 2, no, -1, [value])
		call nvim_win_set_config(0, {'width' : <SID>max_len(s:menu) + 2 })
		setlocal nomodifiable
	else
		let s:menu[no].text = s:menu[no].text[:len] . value
		call popup_settext(a:winid, s:menu)
	endif
endfunction

"-------------------------------------------------------
" show_history
"-------------------------------------------------------
function! s:show_history(winid, key, title) abort
	" 指定されたキーの要素を取得
	let item = s:get_item(a:key)
	if type(item) != v:t_dict | return | endif

	" 画面IDを更新
	let s:m_id = a:key

	" タイトルとメニューの更新と、カーソルを1行目に設定する
	if has('nvim')
		setlocal modifiable
		call nvim_win_set_config(0, {
					\ 'title' : printf(" %s history ", a:title),
					\ 'width' : <SID>max_len(item.old) + 2
					\ })
		call nvim_buf_set_text(0, 0, 0, -1, -1, map(copy(item.old), '" " . v:val'))
		call nvim_win_set_cursor(0, [1, 0])
		setlocal nomodifiable
	else
		call popup_setoptions(a:winid, {'title' : printf(" %s history ", a:title)})
		call popup_settext(a:winid, item.old)
		call win_execute(a:winid, 'call cursor(1, 1)')
	endif
endfunction

"-------------------------------------------------------
" popup_filter
"-------------------------------------------------------
function! s:popup_filter(winid, key) abort
	" CRキーは'l'に化かす
	let key  = a:key ==# "\<CR>" ? "l" : a:key

	" 行番号とキーを組み合わせてユニークなキーコードをつくる
	let lnum =  has('nvim') ? line(".") : line('.', a:winid)
	let unqkey = lnum . key

	if s:is_action() ==# 'm'
		if key ==# 'q'								" Exit
			if has('nvim')
				close
			else
				call popup_close(a:winid, -1)
			endif
			return 1

		elseif key ==# 'g'							" grep
			" Run grep
			if has('nvim')
				call s:popup_callback(a:winid, 0)
			else
				call popup_close(a:winid, 0)
			endif
			return 1

		elseif key ==# 'G'							" grepprgの切り替え
			call gr#grepcmd#change_grepprg()
			call s:rerender_main(a:winid, 1)
			return 1

		elseif key ==# 's' || unqkey ==# '1e'		" 検索パターン
			call s:input_search_pattern(a:winid)
			return 1

		elseif unqkey ==# '1l'						" 検索パターン履歴
			call s:show_history(a:winid, 'p', 'Search pattern')
			return 1

		elseif key ==# 'd' || unqkey ==# '2e'		" 検索開始ディレクトリ
			call s:input_start_directory(a:winid)
			return 1

		elseif unqkey ==# '2l'						" 検索開始ディレクトリ履歴
			call s:show_history(a:winid, 'd', 'Start directory')
			return 1

		elseif unqkey ==# '3j'						" 空白行をスキップ (2行目で'j')
			call win_execute(a:winid, 'normal! 2j')
			return 1

		elseif key ==# 'f' || unqkey ==# '3e'		" 検索フィルタ
			call s:input_file_filter(a:winid)
			return 1

		elseif unqkey ==# '3l'						" 検索フィルタ
			call s:show_history(a:winid, 'f', 'File filter')
			return 1

		elseif unqkey ==# '5k'						" 空白行をスキップ (4行目で'k')
			call win_execute(a:winid, 'normal! 2k')
			return 1

		elseif key ==# 'w' || unqkey ==# '5l'		" 単語検索
			call s:toggle_option(a:winid, 'w')
			return 1

		elseif key ==# 'i' || unqkey ==# '6l'		" 大文字小文字
			call s:toggle_option(a:winid, 'i')
			return 1

		elseif key ==# 'h' || unqkey ==# '7l'		" hlsearch
			call s:toggle_option(a:winid, 'h')
			return 1

		elseif key ==# '1' || unqkey ==# '8l'		" Encoding
			call s:toggle_option(a:winid, 'e')
			return 1
		endif

	else
		if key ==# 'h' || key ==# 'q'
			let item = s:get_item(s:is_action())
			if type(item) == v:t_dict
				call s:rerender_main(a:winid, item.no)
			endif
			return 1

		elseif key ==# 'l'
			let item = s:get_item(s:is_action())
			if type(item) == v:t_dict
				let item.value = get(item.old, lnum - 1, "")
				call s:rerender_main(a:winid, item.no)
			endif
			return 1

		endif
	endif

	if !has('nvim')
		" Other, pass to normal filter
		return popup_filter_menu(a:winid, a:key)
	endif
endfunction

"-------------------------------------------------------
" popup_callback
"-------------------------------------------------------
function! s:popup_callback(winid, result) abort
	if a:result == 0	"Run grep
		call s:run_grep()
	endif
endfunction

"-------------------------------------------------------
" input_search_pattern
"-------------------------------------------------------
function! s:input_search_pattern(winid) abort
	let item = s:get_item('p')
	if type(item) != v:t_dict | return | endif

	let instr = s:input('Search pattern: ', item.value)

	" 入力なしの場合は処理を中断
	if empty(instr) | return | endif

	" 検索パターンを更新
	let item.value = instr

	" 表示をを更新
	call s:rerender_line(a:winid, item)
endfunction

"-------------------------------------------------------
" input_start_directory
"-------------------------------------------------------
function! s:input_start_directory(winid) abort
	let item = s:get_item('d')
	if type(item) != v:t_dict | return | endif

	let dir = s:input('Search start directory: ', item.value, 'dir')

	" 入力なしの場合は処理を中断
	if empty(dir) | return | endif

	" 入力したディレクトリが存在するかチェック
	if !isdirectory(dir)
		call s:msg("WarningMsg", 'Error: ' . dir . " doesn't exist")
		return
	endif

	" 検索開始ディレクトリを更新
	let dir = substitute(dir, has('unix') ? "/$" : "\$", "", "")
	let dir = fnamemodify(dir, ':p:h')
	let item.value = dir

	" 表示をを更新
	call s:rerender_line(a:winid, item)
endfunction

"-------------------------------------------------------
" input_file_filter
"-------------------------------------------------------
function! s:input_file_filter(winid) abort
	let item = s:get_item('f')
	if type(item) != v:t_dict | return | endif

	let instr = s:input('Search in files matching pattern: ')

	" 入力なしの場合は処理を中断
	if empty(instr) | return | endif

	" 検索フィルタを更新
	let item.value = empty(instr) ? '*' : instr

	" 表示をを更新
	call s:rerender_line(a:winid, item)
endfunction

"-------------------------------------------------------
" toggle_option
"-------------------------------------------------------
function! s:toggle_option(winid, key) abort
	let item = s:get_item(a:key)
	if type(item) != v:t_dict | return | endif

	" 設定を反転
	let item.value = xor(item.value, 1)

	" 表示をを更新
	call s:rerender_line(a:winid, item)
endfunction

"-------------------------------------------------------
" update_history
"-------------------------------------------------------
function! s:update_history() abort
	for key in ['p', 'd', 'f']
		let item = s:get_item(key)
		if type(item) != v:t_dict | continue | endif

		let new_list = copy(item.old)

		" 同一要素を削除
		call filter(new_list, 'v:val !=# item.value')

		" 先頭に追加
		call insert(new_list, item.value, 0)

		" 最大 5 個まで保持
		let item.old = new_list[:4]
	endfor
endfunction

"-------------------------------------------------------
" clear_match
"-------------------------------------------------------
function! s:clear_match() abort
	if s:match_id != 0
		if win_id2win(s:match_winid) != 0
			call matchdelete(s:match_id, s:match_winid)
		endif
		let s:match_id = 0
		let s:match_winid = 0
	endif
endfunction

"-------------------------------------------------------
" Run grep
"-------------------------------------------------------
function! s:run_grep() abort
	" 検索パターンが空の場合は中断
	if empty(s:gr.p.value)
		call s:msg("WarningMsg", "No search pattern")
		return 1
	endif

	" Close the QuickFix. and Move latest quickfix
	cclose
	let cnew_count = getqflist({'nr':'$'}).nr - getqflist({'nr':0}).nr
	if cnew_count
		execute printf('cnew %d', cnew_count)
	endif

	" 新しいものは履歴の先頭に追加し、古いものを捨てる
	call s:update_history()

	" >>> grep executing >>>.
	call s:msg("Search", ">>> grep executing >>>")

	" 検索開始ディレクトリに移動
	execute 'lcd '.s:gr.d.value

	" Run grep
	let start_time = reltime()
	silent! execute gr#grepcmd#grep(s:gr.p.value , s:gr.d.value , s:gr.f.value)
	let proc_time = substitute(reltimestr(reltime(start_time)), " ", "", "g")

	" WSL環境だと外部grep終了後、画面表示が追いつかず乱れるため強制的に再描画せせる
	if g:gr_grepprg !=# 'vim grep'
		redraw!
	endif

	" ヒット件数を取得
	let hit_count = getqflist({'size': 1}).size

	" If there is a hit as a result of the search, display the QuickFix and set it to be rewritable.
	if hit_count
		" quicfixウィンドウを開く
		execute 'botright copen'

		" ハイライト消去用augroupを定義
		augroup gr_quickfix_match
			autocmd!
			autocmd BufWinLeave <buffer> call <SID>clear_match()
		augroup END

		" バッファ設定
		set modifiable
		set nowrap

		call s:msg('Special', printf(" %d hits. (%s sec)", hit_count, proc_time))

		" ハイライトが有効の場合の設定
		if gr#is_opt('h')
			let @/ = gr#is_opt('w') ? '\<' . s:gr.p.value . '\>' : s:gr.p.value
			let s:match_winid = win_getid()
			let s:match_id = matchadd('Special', @/)
		endif
	else
		call s:msg("WarningMsg", printf("Search pattern not found. (%s sec)", proc_time))
	endif
endfunction

"-------------------------------------------------------
" gr#is_opt
"-------------------------------------------------------
function! gr#is_opt(key) abort
	let item = s:get_item(a:key)
	if type(item) != v:t_dict | return 0 | endif

	return item.value
endfunction

"-------------------------------------------------------
" gr#start
"-------------------------------------------------------
function! gr#start(range, start, end) abort
	let current_dir = expand('%:p:h')
	let ext = expand('%:e')
	let ext = ext =~? '\v^c(pp)$' ? "c,cpp" : ext
	if !exists('s:gr')
		let s:gr = {}
		let s:gr.p = {'no':1, 'value':'', 'old': []}
		let s:gr.d = {'no':2, 'value':'', 'old': [current_dir]}
		let s:gr.f = {'no':3, 'value':'', 'old': [(empty(ext) ? '*' : ext), 'c,cpp', 'h', 'vim', '*']}
		let s:gr.w = {'no':5, 'value':1}
		let s:gr.i = {'no':6, 'value':0}
		let s:gr.h = {'no':7, 'value':1}
		let s:gr.e = {'no':8, 'value':0}
	endif

	if a:range
		" ビジュアルモードで範囲選択している場合は、選択部分をgrep対象にする
		let temp = @@
		silent normal gvy
		let s:gr.p.value = @@
		let @@ = temp
	else
		" 範囲選択されていない場合は、単語をgrep対象にする
		let s:gr.p.value = expand('<cword>')
	endif

	" 初期検索開始ディレクトリは履歴トップのディレクトリ
	let s:gr.d.value = s:gr.d.old[0]

	" 初期検索フィルタは履歴トップのフィルタ
	let s:gr.f.value = s:gr.f.old[0]

	" カレントディレクトリを履歴に追加する
	if index(s:gr.d.old, current_dir) < 0
		let s:gr.d.old = s:gr.d.old[:3]
		call add(s:gr.d.old, current_dir)
	endif

	" ポップアップを表示
	call s:open_popup()
endfunction

let &cpoptions = s:save_cpo
unlet s:save_cpo

