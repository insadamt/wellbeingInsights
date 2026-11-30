// Maps Linux key codes to a full-size physical layout independent of the user's text layout.
.pragma library

const rows = [
    [[1,"Esc"],[0,"",0.65],[59,"F1"],[60,"F2"],[61,"F3"],[62,"F4"],[0,"",0.35],[63,"F5"],[64,"F6"],[65,"F7"],[66,"F8"],[0,"",0.35],[67,"F9"],[68,"F10"],[87,"F11"],[88,"F12"],[0,"",1.65],[99,"PrtSc"],[70,"ScrLk"],[119,"Pause"]],
    [[41,"`"],[2,"1"],[3,"2"],[4,"3"],[5,"4"],[6,"5"],[7,"6"],[8,"7"],[9,"8"],[10,"9"],[11,"0"],[12,"−"],[13,"="],[14,"Backspace",2],[0,"",0.5],[110,"Ins"],[102,"Home"],[104,"PgUp"],[0,"",0.5],[69,"Num"],[98,"/"],[55,"×"],[74,"−"]],
    [[15,"Tab",1.5],[16,"Q"],[17,"W"],[18,"E"],[19,"R"],[20,"T"],[21,"Y"],[22,"U"],[23,"I"],[24,"O"],[25,"P"],[26,"["],[27,"]"],[43,"\\",1.5],[0,"",0.5],[111,"Del"],[107,"End"],[109,"PgDn"],[0,"",0.5],[71,"7"],[72,"8"],[73,"9"],[78,"+"]],
    [[58,"Caps",1.75],[30,"A"],[31,"S"],[32,"D"],[33,"F"],[34,"G"],[35,"H"],[36,"J"],[37,"K"],[38,"L"],[39,";"],[40,"'"],[28,"Enter",2.25],[0,"",4],[75,"4"],[76,"5"],[77,"6"]],
    [[42,"Shift",2.25],[44,"Z"],[45,"X"],[46,"C"],[47,"V"],[48,"B"],[49,"N"],[50,"M"],[51,","],[52,"."],[53,"/"],[54,"Shift",2.75],[0,"",1.5],[103,"↑"],[0,"",1.5],[79,"1"],[80,"2"],[81,"3"],[96,"Enter"]],
    [[29,"Ctrl",1.25],[125,"Meta",1.25],[56,"Alt",1.25],[57,"Space",6.25],[100,"Alt",1.25],[126,"Meta",1.25],[127,"Menu",1.25],[97,"Ctrl",1.25],[0,"",0.5],[105,"←"],[108,"↓"],[106,"→"],[0,"",0.5],[82,"0",2],[83,"."]]
];
const media = {113:"Mute",114:"Volume −",115:"Volume +",116:"Power",142:"Sleep",158:"Back",159:"Forward",
               161:"Eject",163:"Next track",164:"Play/Pause",165:"Previous track",166:"Stop",
               172:"Home page",173:"Refresh",174:"Exit",224:"Brightness −",225:"Brightness +",
               228:"Keyboard light −",229:"Keyboard light +",248:"Mic mute"};
const other = {86:"ISO extra",89:"Intl Ro",90:"Katakana",91:"Hiragana",92:"Convert",
               93:"Kana",94:"Non-convert",95:"JIS numpad comma",117:"Numpad =",
               121:"Numpad comma",124:"Intl Yen",139:"Context menu",464:"Fn"};
const mainCodes = rows.reduce((keys, row) => keys.concat(row), []).filter(key => key[0]).map(key => key[0]);

function extras(counts) {
    return Array.from(new Set([...Object.keys(media), ...Object.keys(counts)]))
        .map(Number).filter(code => !mainCodes.includes(code))
        .sort((a, b) => Number(!(a in media)) - Number(!(b in media)) || a - b)
        .map(code => [code, media[code] || other[code] || (code >= 183 && code <= 194 ? "F" + (code - 170) : "Key " + code)]);
}
