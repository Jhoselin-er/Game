-- Game Entities
local Story = require("tinta.love")
local json = require("libraries/json")
local player = {}
local npc = {}
local deadBody = {}

-- Ink / Dialogue state
local dialogue = {
    active = false,
    text = "",
    choices = {},
    rawStory = nil,
    currentKnot = nil
}
local waitingForNpc = true

function love.load()
    dialogueFont = love.graphics.newFont(16)
    choiceFont = love.graphics.newFont(14)

    camera = require 'libraries/camera'
    cam = camera()
    cam.scale = 2.8

    anim8 = require 'libraries/anim8'
    love.graphics.setDefaultFilter("nearest", "nearest")

    sti = require 'libraries/sti'
    gameMap = sti('maps/train.lua')

    menuTitleFont = love.graphics.newFont(48)
    menuButtonFont = love.graphics.newFont(24)

    -- Player setup
    player = {}
    player.speed = 1
    player.spriteSheet = love.graphics.newImage('sprites/player-sheet.png')
    player.grid = anim8.newGrid(12, 18, player.spriteSheet:getWidth(), player.spriteSheet:getHeight())

    player.animations = {}
    player.animations.down = anim8.newAnimation(player.grid('1-4', 1), 0.2)
    player.animations.left = anim8.newAnimation(player.grid('1-4', 2), 0.2)
    player.animations.right = anim8.newAnimation(player.grid('1-4', 3), 0.2)
    player.animations.up = anim8.newAnimation(player.grid('1-4', 4), 0.2)

    player.anim = player.animations.left

    -- Living NPC (the 1 suspect to interrogate)
    npc.spriteSheet = love.graphics.newImage("sprites/player-npc-sheet.png")
    npc.grid = anim8.newGrid(12, 18, npc.spriteSheet:getWidth(), npc.spriteSheet:getHeight())
    npc.anim = anim8.newAnimation(npc.grid("1-4", 1), 0.2)

    -- Dead Body (uses the same sprite sheet, laid flat on the floor)
    deadBody.anim = anim8.newAnimation(npc.grid("1-4", 1), 0.2)

    local storyDefinition = import("dialogue/suspect")
    story = Story(storyDefinition)

    -- Night lighting shader
    lightShader = love.graphics.newShader([[
        extern vec2 lightPos;
        extern number lightRadius;
        extern number darkness;
        extern number softness;

        vec4 effect(vec4 color, Image texture, vec2 texture_coords, vec2 screen_coords)
        {
            number dist = distance(screen_coords, lightPos);

            number shadow = smoothstep(
                lightRadius - softness,
                lightRadius,
                dist
            );

            number alpha = darkness * shadow;

            return vec4(0.0, 0.0, 0.0, alpha);
        }
    ]])

    resetGame()
end

function resetGame()
    -- Reset player position
    player.x = 64
    player.y = 72

    -- Reset suspect NPC position
    npc.x = 78
    npc.y = 200

    -- Reset dead body position
    deadBody.x = 130
    deadBody.y = 110

    -- Reset dialogue state
    dialogue.active = false
    dialogue.text = ""
    dialogue.choices = {}
    waitingForNpc = true

    -- Reset game state to main menu
    gameState = "mainMenu"
end

function startNewGame()
    local storyDefinition = import("dialogue/suspect")
    story = Story(storyDefinition)

    -- Do NOT auto-start dialogue; wait until player walks up to the NPC and presses [E]
    gameState = "play"
    dialogue.active = false
    waitingForNpc = true

    cam:lookAt(player.x, player.y)
end

function love.update(dt)
    if gameState ~= "play" then
        return
    end

    npc.anim:update(dt)

    -- Lock player movement while talking
    if not dialogue.active then
        local isMoving = false

        if love.keyboard.isDown("right") then
            player.x = player.x + player.speed
            player.anim = player.animations.right
            isMoving = true
        end

        if love.keyboard.isDown("left") then
            player.x = player.x - player.speed
            player.anim = player.animations.left
            isMoving = true
        end

        if love.keyboard.isDown("down") then
            player.y = player.y + player.speed
            player.anim = player.animations.down
            isMoving = true
        end

        if love.keyboard.isDown("up") then
            player.y = player.y - player.speed
            player.anim = player.animations.up
            isMoving = true
        end

        if isMoving == false then
            player.anim:gotoFrame(2)
        end

        player.anim:update(dt)
    end

    -- Map dimensions
    local mapW = gameMap.width * gameMap.tilewidth
    local mapH = gameMap.height * gameMap.tileheight

    -- Keep player inside the map
    local playerHalfW = 36
    local playerHalfH = 54

    player.x = math.max(playerHalfW, math.min(player.x, mapW - playerHalfW))
    player.y = math.max(playerHalfH, math.min(player.y, mapH - playerHalfH))

    -- Camera dimensions
    local zoom = cam.scale
    local w = love.graphics.getWidth() / zoom
    local h = love.graphics.getHeight() / zoom

    local halfW = w / 2
    local halfH = h / 2

    local cameraX = player.x
    local cameraY = player.y

    -- Horizontal camera boundaries
    if mapW > w then
        cameraX = math.max(halfW, math.min(cameraX, mapW - halfW))
    else
        cameraX = mapW / 2
    end

    -- Vertical camera boundaries
    if mapH > h then
        cameraY = math.max(halfH, math.min(cameraY, mapH - halfH))
    else
        cameraY = mapH / 2
    end

    cam:lookAt(cameraX, cameraY)
end

------ Dialogue ------
function startDialogue()
    dialogue.active = true
    dialogue.text = ""
    dialogue.choices = {}

    advanceDialogue()
end

function advanceDialogue()
    local textLines = {}

    while story:canContinue() do
        local line = story:Continue()
        table.insert(textLines, line)
    end

    dialogue.text = table.concat(textLines, "\n")
    dialogue.choices = {}

    local choices = story:currentChoices()

    for i, choice in ipairs(choices) do
        table.insert(dialogue.choices, {
            text = choice.text
        })
    end

    -- Close the dialogue and trigger Game Over when the story reaches its end
    if dialogue.text == "" and #dialogue.choices == 0 then
        dialogue.active = false
        gameState = "gameOver"
    end
end

function chooseOption(index)
    if dialogue.choices[index] then
        story:ChooseChoiceIndex(index)

        dialogue.text = ""
        dialogue.choices = {}

        advanceDialogue()
    end
end

function love.keypressed(key)
    if dialogue.active then
        local numkey = tonumber(key)

        if numkey and dialogue.choices[numkey] then
            chooseOption(numkey)
        elseif key == "space" or key == "return" then
            if #dialogue.choices == 0 then
                dialogue.active = false
                gameState = "gameOver"
            end
        end

        return
    end

    if gameState == "play" and key == "e" then
        if waitingForNpc then
            local dist = math.sqrt(
                (player.x - npc.x)^2 +
                (player.y - npc.y)^2
            )

            if dist < 60 then
                waitingForNpc = false
                startDialogue()
            end
        end
        return
    end

    if key == "return" and gameState == "mainMenu" then
        startNewGame()
        return
    end

    if key == "return" and gameState == "gameOver" then
        resetGame()
        return
    end
end

function love.mousepressed(x, y, button)
    if button ~= 1 then
        return
    end

    if gameState == "mainMenu" then
        local w = love.graphics.getWidth()
        local h = love.graphics.getHeight()

        local buttonW = 250
        local buttonH = 55
        local buttonX = w / 2 - buttonW / 2

        local startY = h * 0.50
        local exitY = h * 0.65

        -- Start Game
        if x >= buttonX and x <= buttonX + buttonW and
           y >= startY and y <= startY + buttonH then
            startNewGame()

        -- Exit
        elseif x >= buttonX and x <= buttonX + buttonW and
               y >= exitY and y <= exitY + buttonH then
            love.event.quit()
        end
    end
end

function drawMenuButton(text, y)
    local w = love.graphics.getWidth()
    local buttonW = 250
    local buttonH = 55
    local x = w / 2 - buttonW / 2

    local mouseX, mouseY = love.mouse.getPosition()

    local hovering =
        mouseX >= x and mouseX <= x + buttonW and
        mouseY >= y and mouseY <= y + buttonH

    if hovering then
        love.graphics.setColor(0.6, 0.4, 0.2)
    else
        love.graphics.setColor(0.2, 0.2, 0.2)
    end

    love.graphics.rectangle("fill", x, y, buttonW, buttonH, 8, 8)

    love.graphics.setColor(0.8, 0.7, 0.5)
    love.graphics.rectangle("line", x, y, buttonW, buttonH, 8, 8)

    love.graphics.setFont(menuButtonFont)
    love.graphics.setColor(1, 1, 1)

    love.graphics.printf(text, x, y + 12, buttonW, "center")

    return hovering
end

function love.draw()
    if gameState == "mainMenu" then
        local w = love.graphics.getWidth()
        local h = love.graphics.getHeight()

        love.graphics.setColor(0.05, 0.05, 0.08)
        love.graphics.rectangle("fill", 0, 0, w, h)

        love.graphics.setFont(menuTitleFont)
        love.graphics.setColor(0.9, 0.8, 0.6)
        love.graphics.printf("THE MYSTERY TRAIN", 0, h * 0.25, w, "center")

        drawMenuButton("START GAME", h * 0.50)
        drawMenuButton("EXIT", h * 0.65)

        love.graphics.setColor(1, 1, 1)

    elseif gameState == "play" or gameState == "dialogue" then
        cam:attach()

            gameMap:drawLayer(gameMap.layers["Floor"])
            gameMap:drawLayer(gameMap.layers["walls"])
            gameMap:drawLayer(gameMap.layers["objects"])

            -- Draw the dead body rotated 90 degrees on the floor
            deadBody.anim:gotoFrame(1)
            deadBody.anim:draw(npc.spriteSheet, deadBody.x, deadBody.y, math.pi / 2, 1.5, 1.5, 6, 9)

            -- Draw the suspect NPC
            npc.anim:draw(npc.spriteSheet, npc.x, npc.y, 0, 1.5, 1.5, 6, 9)

            -- Draw the player
            player.anim:draw(player.spriteSheet, player.x, player.y, nil, 1.5, nil, 6, 9)

        cam:detach()

        -- Night lighting
        local lightX, lightY = cam:cameraCoords(player.x, player.y)

        lightShader:send("lightPos", {lightX, lightY})
        lightShader:send("lightRadius", 140)
        lightShader:send("darkness", 0.85)
        lightShader:send("softness", 60)

        love.graphics.setShader(lightShader)
        love.graphics.setColor(1, 1, 1, 1)

        love.graphics.rectangle(
            "fill",
            0,
            0,
            love.graphics.getWidth(),
            love.graphics.getHeight()
        )

        love.graphics.setShader()

        local dist = math.sqrt((player.x - npc.x)^2 + (player.y - npc.y)^2)

        if dist < 60 and not dialogue.active and waitingForNpc then
            love.graphics.setFont(dialogueFont)
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.print("Press [E] to Interrogate", 10, 10)
        end

        if dialogue.active then
            local screenW = love.graphics.getWidth()
            local screenH = love.graphics.getHeight()

            local boxW = screenW - 40
            local boxH = 260
            local boxX = 20
            local boxY = screenH - boxH - 20

            -- Dialogue background
            love.graphics.setColor(0.05, 0.05, 0.08, 0.95)
            love.graphics.rectangle("fill", boxX, boxY, boxW, boxH, 8, 8)

            love.graphics.setColor(0.8, 0.7, 0.5)
            love.graphics.rectangle("line", boxX, boxY, boxW, boxH, 8, 8)

            -- Story text
            love.graphics.setColor(1, 1, 1)
            love.graphics.setFont(dialogueFont)

            love.graphics.printf(
                dialogue.text,
                boxX + 20,
                boxY + 20,
                boxW - 40,
                "left"
            )

            -- Calculate how much space the story text uses
            local _, textLines = dialogueFont:getWrap(dialogue.text, boxW - 40)

            local textHeight =
                #textLines * dialogueFont:getHeight() * dialogueFont:getLineHeight()

            -- Choices start underneath the story text
            love.graphics.setFont(choiceFont)

            local choiceY = boxY + 20 + textHeight + 25

            if #dialogue.choices > 0 then
                for i, choice in ipairs(dialogue.choices) do
                    local choiceText = i .. ". " .. choice.text

                    love.graphics.printf(
                        choiceText,
                        boxX + 20,
                        choiceY,
                        boxW - 40,
                        "left"
                    )

                    local _, choiceLines = choiceFont:getWrap(choiceText, boxW - 40)

                    choiceY = choiceY +
                        (#choiceLines * choiceFont:getHeight() * choiceFont:getLineHeight()) + 10
                end
            else
                love.graphics.setColor(0.7, 0.7, 0.7)
                love.graphics.printf("[Press Space or Enter to finish]", boxX + 20, boxY + boxH - 35, boxW - 40, "right")
            end

            love.graphics.setColor(1, 1, 1)
        end

    elseif gameState == "gameOver" then
        local w = love.graphics.getWidth()
        local h = love.graphics.getHeight()

        love.graphics.setFont(menuButtonFont)
        love.graphics.setColor(1, 1, 1)
        love.graphics.printf("Game Over! Press Enter to Restart", 0, h / 2, w, "center")
    end
end