# informal_lib2

Набор утилит для аддонов Garry's Mod. Всё лежит в `inf_lib` и доступно на сервере и клиенте.

## Установка

Скопируй папку [informal_lib2](informal_lib2/) из репозитория в `garrysmod/addons/`. Проверь путь до загрузчика, чтобы не было лишней вложенности.

```text
garrysmod/addons/informal_lib2/lua/autorun/informal_lib2_init.lua
```

Модули подключаются автоматически. Если твой аддон тоже стартует из `autorun`, убедись, что он загружается после `informal_lib2_init.lua`.

## Модули

| Модуль | Что внутри |
| --- | --- |
| [inf_lib.tablea](informal_lib2/lua/informal_lib2/modules/02_utils/sh_tablea.lua) | Фильтрация, группировка, сортировка и копирование таблиц |
| [inf_lib.funca](informal_lib2/lua/informal_lib2/modules/02_utils/sh_funca.lua) | `bind`, `once`, `memoize`, `debounce`, `throttle` |
| [inf_lib.net](informal_lib2/lua/informal_lib2/modules/02_utils/sh_net.lua) | Отправка сообщений, RPC, схемы, лимиты и статистика |
| [inf_lib.netguard](informal_lib2/lua/informal_lib2/modules/02_utils/sh_netguard.lua) | Проверки игрока и аргументов для сетевых обработчиков |
| [inf_lib.steamid](informal_lib2/lua/informal_lib2/modules/02_utils/sh_steamid.lua) | Конвертация SteamID и SteamID64, разбор аргументов команд, поиск игрока |
| [inf_lib.enum](informal_lib2/lua/informal_lib2/modules/01_base/sh_enum.lua) | Перечисления и битовые флаги |
| [inf_lib.oop](informal_lib2/lua/informal_lib2/modules/01_base/sh_oop.lua) | Классы, наследование и миксины |
| [inf_lib.include](informal_lib2/lua/informal_lib2/modules/01_base/sh_include.lua) | Рекурсивное подключение файлов по префиксам `sv_`, `cl_`, `sh_` |

## Примеры

Сгруппировать игроков по командам и вывести ники.

```lua
local t = inf_lib.tablea

local teams = t.groupBy(player.GetHumans(), function(ply)
    return ply:Team()
end)

for id, players in pairs(teams) do
    local names = t.map(players, function(ply) -- достаточно просто, не так ли?
        return ply:Nick()
    end)

    print(team.GetName(id), table.concat(names, ", "))
end
```

Запросить у сервера время с начала карты. Положи код в общий файл и вызови `map_time` в клиентской консоли.

```lua
local n = inf_lib.net.namespace("example")

if SERVER then
    n.hookRPC("mapTime", function(ply)
        return math.floor(CurTime())
    end)

    n.limitRPC("mapTime", 1, 2)
else
    concommand.Add("map_time", function()
        n.request("mapTime", nil, function(ok, result)
            if not ok then
                print("Ошибка запроса", result)
                return
            end

            print("Время на карте в секундах", result)
        end, 5)
    end)
end
```

Здесь сервер принимает один запрос от игрока раз в две секунды. Клиент ждёт ответ до пяти секунд.