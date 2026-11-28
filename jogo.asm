; ============================================================================
;  CIDADE ICMC - jogo de construir cidade para o Processador ICMC
;  SSC0513 Organizacao e Arquitetura de Computadores - ICMC-USP - 2026
;
;  Objetivo: chegar a 100 mil habitantes antes do dia 999.
;  Regras e balanceamento: DESIGN.md
;
;  Tela (40 x 30 caracteres):
;    linha 0        : em branco (borda de cima)
;    linha 1        : dinheiro, populacao, energia (consumo/producao), dia
;                     (cada dia e' uma atualizacao, 10 s)
;    linha 2        : em branco
;    linha 3        : roleta: CONSTRUIR: < acao > VALOR: $preco
;    linhas 4 a 29  : cidade, grid de 20 x 13 blocos de 2 x 2 caracteres
;
;  Convencoes:
;    - populacao, casas, servico e empregos sao guardados em DEZENAS de
;      pessoas (100 mil = 10000) para caber em 16 bits; na tela imprime-se
;      um "0" a mais no fim.
;    - toda rotina salva na pilha os registradores que usa.
;    - cor = numero somado ao caractere (tabela abaixo).
;
;  Cores:  0 branco     256 marrom   512 verde    768 oliva
;          1024 marinho 1280 roxo    1536 teal    1792 prata
;          2048 cinza   2304 vermelho 2560 lima   2816 amarelo
;          3072 azul    3328 rosa    3584 aqua    3840 preto
; ============================================================================

jmp main

; ----------------------------------------------------------------------------
;  Estado do jogo
; ----------------------------------------------------------------------------
tipo : var #260         ; tipo de cada bloco: 0 vazio, 1 casa, 2 comercio,
                        ; 3 industria, 4 usina pequena, 5 usina grande
nivel : var #260        ; nivel de cada bloco (1 a 3; usina sempre 1)
luz : var #260          ; 1 se o bloco recebeu energia na ultima conta
terreno : var #260      ; chao de cada bloco: 0 grama, 1 terra
semente : var #1        ; estado do gerador de numeros aleatorios

sel : var #1            ; bloco selecionado (0 a 259)
ferr : var #1           ; acao da roleta: 0 casa ... 4 usina grande, 5 demolir
dinheiro : var #1
popul : var #1            ; populacao em dezenas
prod : var #1           ; energia produzida pelas usinas
cons : var #1           ; energia pedida por todos os blocos (com e sem luz)
apagao : var #1         ; 1 se cons > prod

; Os tres grupos abaixo ficam em sequencia (casa, comercio, industria) para
; serem acessados como vetor: endereco = base + (tipo - 1).
totR : var #1           ; casas (dezenas de pessoas) dos blocos com luz
totC : var #1           ; servico do comercio
totI : var #1           ; empregos da industria
eR : var #1             ; energia consumida pelas casas com luz
eC : var #1
eI : var #1
candR : var #1          ; blocos com luz que ainda podem subir de nivel
candC : var #1
candI : var #1

dia : var #1            ; dia do jogo (1 por atualizacao, 10 s); prazo: dia 999
subtick : var #1        ; 0 a 9: posicao na barra de ritmo
voltas : var #1         ; voltas do laco principal desde o ultimo subtick
resultado : var #1      ; 0 jogando, 1 venceu, 2 acabou o prazo
subiu : var #1          ; 1 se algum bloco subiu de nivel nesta atualizacao
apagaoAntes : var #1    ; apagao da atualizacao anterior (som so quando comeca)
qtd : var #6            ; quantos blocos de cada tipo existem (Recalcula)
centavos : var #1       ; receita que ainda nao fechou $1 (dezesseis avos)
usinaGratis : var #1    ; 1 = a proxima usina pequena nao custa nada
acelerado : var #1      ; 1 = tempo 4 vezes mais rapido (tecla +)
setaVoltas : var #1     ; voltas que faltam para a seta da roleta reaparecer
cursorAceso : var #1    ; 1 = cursor mostrando o contorno
piscaVoltas : var #1    ; voltas desde a ultima troca do cursor

; Voltas que a seta da roleta fica apagada ao apertar J ou K (~0,12 s).
voltasSeta : var #1
static voltasSeta + #0, #2000

; Voltas do laco principal entre duas trocas do cursor (pisca). Metade de
; voltasPorSub: o cursor troca a cada ~0,5 s.
voltasPisca : var #1
static voltasPisca + #0, #8050

; Ritmo. Cada volta do laco principal custa cerca de 2 * esperaN + 31
; instrucoes. O simulador do professor roda ~32,7 milhoes de instrucoes por
; segundo (medido em 18/10/2026), entao 16100 voltas = 1 s = 1 subtick e
; 10 subticks = 1 atualizacao = 10 s. Calibrar: ver FERRAMENTAS.md.
esperaN : var #1
static esperaN + #0, #1000
voltasPorSub : var #1
static voltasPorSub + #0, #16100

; ----------------------------------------------------------------------------
;  Tabelas
; ----------------------------------------------------------------------------
custo : var #6          ; preco inicial por tipo (ver Preco)
static custo + #0, #0
static custo + #1, #40
static custo + #2, #60
static custo + #3, #150
static custo + #4, #400
static custo + #5, #2500

aumento : var #6        ; o preco sobe isto a cada unidade do tipo no mapa
static aumento + #0, #0
static aumento + #1, #5
static aumento + #2, #10
static aumento + #3, #25
static aumento + #4, #200
static aumento + #5, #1000

corTipo : var #6
static corTipo + #0, #3584      ; chao (a cor real vem de corTerreno)
static corTipo + #1, #2816      ; casa: amarelo
static corTipo + #2, #3328      ; comercio: rosa
static corTipo + #3, #2048      ; industria: cinza
static corTipo + #4, #2304      ; usinas: vermelho
static corTipo + #5, #2304

corTerreno : var #2     ; cor do chao (liso) por terreno
static corTerreno + #0, #3584   ; grama: aqua (o verde mais claro da paleta)
static corTerreno + #1, #256    ; terra: marrom (unico marrom da paleta)

capNivel : var #4       ; casas / servico / empregos por nivel, em dezenas
static capNivel + #0, #0
static capNivel + #1, #10       ; 100 pessoas
static capNivel + #2, #50       ; 500
static capNivel + #3, #300      ; 3000

energia : var #16       ; consumo por (tipo * 4 + nivel), tipos 0 a 3
static energia + #5, #1         ; casa
static energia + #6, #2
static energia + #7, #5
static energia + #9, #1         ; comercio
static energia + #10, #3
static energia + #11, #6
static energia + #13, #2        ; industria
static energia + #14, #5
static energia + #15, #10

; Desenho de cada bloco: 4 caracteres (sup. esq., sup. dir., inf. esq.,
; inf. dir.) em glifo + (tipo * 4 + nivel) * 4. Os desenhos ficam em
; arte/blocos.txt; arte/gera_arte.py gera o charmap.mif e a tabela abaixo.
; >>> glifos (gerado por arte/gera_arte.py a partir de arte/blocos.txt)
glifo : var #96
static glifo + #0, #1          ; chao
static glifo + #1, #1
static glifo + #2, #1
static glifo + #3, #1
static glifo + #4, #1          ; chao
static glifo + #5, #1
static glifo + #6, #1
static glifo + #7, #1
static glifo + #20, #7          ; casa1
static glifo + #21, #8
static glifo + #22, #9
static glifo + #23, #10
static glifo + #24, #11          ; casa2
static glifo + #25, #12
static glifo + #26, #13
static glifo + #27, #14
static glifo + #28, #15          ; casa3
static glifo + #29, #16
static glifo + #30, #17
static glifo + #31, #18
static glifo + #36, #19          ; comercio1
static glifo + #37, #20
static glifo + #38, #21
static glifo + #39, #22
static glifo + #40, #23          ; comercio2
static glifo + #41, #24
static glifo + #42, #25
static glifo + #43, #26
static glifo + #44, #27          ; comercio3
static glifo + #45, #28
static glifo + #46, #29
static glifo + #47, #30
static glifo + #52, #31          ; industria1
static glifo + #53, #97
static glifo + #54, #98
static glifo + #55, #99
static glifo + #56, #100          ; industria2
static glifo + #57, #101
static glifo + #58, #102
static glifo + #59, #103
static glifo + #60, #104          ; industria3
static glifo + #61, #105
static glifo + #62, #106
static glifo + #63, #107
static glifo + #68, #108          ; usina_pequena
static glifo + #69, #109
static glifo + #70, #110
static glifo + #71, #111
static glifo + #84, #112          ; usina_grande
static glifo + #85, #113
static glifo + #86, #114
static glifo + #87, #115
glifoSel : var #4
static glifoSel + #0, #2          ; cursor
static glifoSel + #1, #3
static glifoSel + #2, #5
static glifoSel + #3, #6
iconePessoa : var #1
static iconePessoa + #0, #116
iconeRaio : var #1
static iconeRaio + #0, #117
iconeSeta_esq : var #1
static iconeSeta_esq + #0, #118
iconeSeta_dir : var #1
static iconeSeta_dir + #0, #119
; <<< glifos

; ----------------------------------------------------------------------------
;  Sons: instrucao SOUND do simulador do professor (frequencia em Hz,
;  duracao em ms, onda: 0 seno, 1 quadrada, 2 triangulo, 3 dente de serra).
;  O simulador PARA enquanto o som toca, entao so notas curtas no jogo.
;  Cada melodia: trincas (frequencia, duracao, onda) terminadas por 0.
; ----------------------------------------------------------------------------
somDemole : var #7
static somDemole + #0, #440
static somDemole + #1, #40
static somDemole + #2, #2
static somDemole + #3, #220
static somDemole + #4, #60
static somDemole + #5, #2
static somDemole + #6, #0
somErro : var #4
static somErro + #0, #140
static somErro + #1, #90
static somErro + #2, #1
static somErro + #3, #0
somNivel : var #7
static somNivel + #0, #660
static somNivel + #1, #30
static somNivel + #2, #2
static somNivel + #3, #990
static somNivel + #4, #40
static somNivel + #5, #2
static somNivel + #6, #0
somApagao : var #7
static somApagao + #0, #200
static somApagao + #1, #120
static somApagao + #2, #3
static somApagao + #3, #150
static somApagao + #4, #160
static somApagao + #5, #3
static somApagao + #6, #0
somEnter : var #4
static somEnter + #0, #1047
static somEnter + #1, #40
static somEnter + #2, #2
static somEnter + #3, #0
somVitoria : var #13
static somVitoria + #0, #523
static somVitoria + #1, #120
static somVitoria + #2, #1
static somVitoria + #3, #659
static somVitoria + #4, #120
static somVitoria + #5, #1
static somVitoria + #6, #784
static somVitoria + #7, #120
static somVitoria + #8, #1
static somVitoria + #9, #1047
static somVitoria + #10, #350
static somVitoria + #11, #1
static somVitoria + #12, #0
somDerrota : var #10
static somDerrota + #0, #392
static somDerrota + #1, #220
static somDerrota + #2, #2
static somDerrota + #3, #330
static somDerrota + #4, #220
static somDerrota + #5, #2
static somDerrota + #6, #262
static somDerrota + #7, #450
static somDerrota + #8, #2
static somDerrota + #9, #0

somRoletaEsq : var #4
static somRoletaEsq + #0, #900
static somRoletaEsq + #1, #40
static somRoletaEsq + #2, #2
static somRoletaEsq + #3, #0
somRoletaDir : var #4
static somRoletaDir + #0, #1200
static somRoletaDir + #1, #40
static somRoletaDir + #2, #2
static somRoletaDir + #3, #0
somCasa : var #7
static somCasa + #0, #784
static somCasa + #1, #40
static somCasa + #2, #2
static somCasa + #3, #1047
static somCasa + #4, #60
static somCasa + #5, #2
static somCasa + #6, #0
somComercio : var #10
static somComercio + #0, #659
static somComercio + #1, #35
static somComercio + #2, #1
static somComercio + #3, #880
static somComercio + #4, #35
static somComercio + #5, #1
static somComercio + #6, #1175
static somComercio + #7, #45
static somComercio + #8, #1
static somComercio + #9, #0
somIndustria : var #7
static somIndustria + #0, #196
static somIndustria + #1, #50
static somIndustria + #2, #3
static somIndustria + #3, #262
static somIndustria + #4, #70
static somIndustria + #5, #3
static somIndustria + #6, #0
somUsina : var #10
static somUsina + #0, #110
static somUsina + #1, #40
static somUsina + #2, #1
static somUsina + #3, #220
static somUsina + #4, #40
static somUsina + #5, #1
static somUsina + #6, #440
static somUsina + #7, #70
static somUsina + #8, #1
static somUsina + #9, #0
somUsinaG : var #13
static somUsinaG + #0, #110
static somUsinaG + #1, #35
static somUsinaG + #2, #1
static somUsinaG + #3, #220
static somUsinaG + #4, #35
static somUsinaG + #5, #1
static somUsinaG + #6, #440
static somUsinaG + #7, #35
static somUsinaG + #8, #1
static somUsinaG + #9, #880
static somUsinaG + #10, #70
static somUsinaG + #11, #1
static somUsinaG + #12, #0
somSaiGente : var #7
static somSaiGente + #0, #520
static somSaiGente + #1, #40
static somSaiGente + #2, #0
static somSaiGente + #3, #390
static somSaiGente + #4, #60
static somSaiGente + #5, #0
static somSaiGente + #6, #0
somAceleraOn : var #10
static somAceleraOn + #0, #440
static somAceleraOn + #1, #30
static somAceleraOn + #2, #2
static somAceleraOn + #3, #660
static somAceleraOn + #4, #30
static somAceleraOn + #5, #2
static somAceleraOn + #6, #880
static somAceleraOn + #7, #40
static somAceleraOn + #8, #2
static somAceleraOn + #9, #0
somAceleraOff : var #10
static somAceleraOff + #0, #880
static somAceleraOff + #1, #30
static somAceleraOff + #2, #2
static somAceleraOff + #3, #660
static somAceleraOff + #4, #30
static somAceleraOff + #5, #2
static somAceleraOff + #6, #440
static somAceleraOff + #7, #40
static somAceleraOff + #8, #2
static somAceleraOff + #9, #0
somReset : var #10
static somReset + #0, #1047
static somReset + #1, #40
static somReset + #2, #1
static somReset + #3, #523
static somReset + #4, #40
static somReset + #5, #1
static somReset + #6, #262
static somReset + #7, #80
static somReset + #8, #1
static somReset + #9, #0
somTipo : var #6        ; som de construir de cada tipo
static somTipo + #0, #somErro
static somTipo + #1, #somCasa
static somTipo + #2, #somComercio
static somTipo + #3, #somIndustria
static somTipo + #4, #somUsina
static somTipo + #5, #somUsinaG

; Nomes da roleta: 6 nomes de 12 letras + '\0' (13 posicoes cada)
nomes : string "CASA        "
        string "COMERCIO    "
        string "INDUSTRIA   "
        string "USINA PEQ.  "
        string "USINA GRANDE"
        string "DEMOLIR     "

; ----------------------------------------------------------------------------
;  Textos
; ----------------------------------------------------------------------------
txtHudA   : string "$                         /      DIA    "
txtHudB   : string "CONSTRUIR:                VALOR: $      "

; Telas iniciais: textos em tabelas (posicao, cor, texto) lidas por
; ImprimeTabela, e desenhos em tabelas (posicao, deslocamento no glifo, cor)
; lidas por DesenhaTabGlifos. Telas: titulo (com a historia) e tutorial.
titNome   : string "C I D A D E   I C M C"
titHist1  : string "CONQUISTE CEM MIL PESSOAS"
titHist2  : string "ANTES QUE SEU MANDATO ACABE"
tabTitulo : var #10
static tabTitulo + #0, #249
static tabTitulo + #1, #2816
static tabTitulo + #2, #titNome
static tabTitulo + #3, #567
static tabTitulo + #4, #0
static tabTitulo + #5, #titHist1
static tabTitulo + #6, #646
static tabTitulo + #7, #0
static tabTitulo + #8, #titHist2
static tabTitulo + #9, #65535          ; fim da tabela
glfTitulo : var #19
static glfTitulo + #0, #371
static glfTitulo + #1, #28
static glfTitulo + #2, #2816
static glfTitulo + #3, #374
static glfTitulo + #4, #44
static glfTitulo + #5, #3328
static glfTitulo + #6, #377
static glfTitulo + #7, #60
static glfTitulo + #8, #2048
static glfTitulo + #9, #380
static glfTitulo + #10, #84
static glfTitulo + #11, #2304
static glfTitulo + #12, #383
static glfTitulo + #13, #40
static glfTitulo + #14, #3328
static glfTitulo + #15, #386
static glfTitulo + #16, #24
static glfTitulo + #17, #2816
static glfTitulo + #18, #65535          ; fim da tabela
titEnter  : string "APERTE ENTER PARA TUTORIAL"
tutLeg    : string "LEGENDA"
tutCasa   : string "CASA"
tutCasaD  : string "ONDE O POVO MORA"
tutCom    : string "COMERCIO"
tutComD   : string "SEM ELE O POVO VAI EMBORA"
tutInd    : string "INDUSTRIA"
tutIndD   : string "SEM EMPREGO O POVO SAI"
tutUsi    : string "USINA"
tutUsiD   : string "DA ENERGIA, MAS TEM LIMITE"
tutCtl    : string "CONTROLES"
tutT1     : string "WASD/SETAS"
tutA1     : string "ANDAR"
tutT2     : string "J/K"
tutA2     : string "ESCOLHER"
tutT3     : string "ESPACO"
tutA3     : string "CONSTRUIR"
tutT4     : string "+"
tutA4     : string "ACELERA"
tutT5     : string "R"
tutA5     : string "REINICIA"
tabTutorial : var #61
static tabTutorial + #0, #96
static tabTutorial + #1, #2816
static tabTutorial + #2, #tutLeg
static tabTutorial + #3, #208
static tabTutorial + #4, #2816
static tabTutorial + #5, #tutCasa
static tabTutorial + #6, #248
static tabTutorial + #7, #0
static tabTutorial + #8, #tutCasaD
static tabTutorial + #9, #328
static tabTutorial + #10, #3328
static tabTutorial + #11, #tutCom
static tabTutorial + #12, #368
static tabTutorial + #13, #0
static tabTutorial + #14, #tutComD
static tabTutorial + #15, #448
static tabTutorial + #16, #2048
static tabTutorial + #17, #tutInd
static tabTutorial + #18, #488
static tabTutorial + #19, #0
static tabTutorial + #20, #tutIndD
static tabTutorial + #21, #568
static tabTutorial + #22, #2304
static tabTutorial + #23, #tutUsi
static tabTutorial + #24, #608
static tabTutorial + #25, #0
static tabTutorial + #26, #tutUsiD
static tabTutorial + #27, #815
static tabTutorial + #28, #2816
static tabTutorial + #29, #tutCtl
static tabTutorial + #30, #884
static tabTutorial + #31, #3584
static tabTutorial + #32, #tutT1
static tabTutorial + #33, #895
static tabTutorial + #34, #0
static tabTutorial + #35, #tutA1
static tabTutorial + #36, #905
static tabTutorial + #37, #3584
static tabTutorial + #38, #tutT2
static tabTutorial + #39, #909
static tabTutorial + #40, #0
static tabTutorial + #41, #tutA2
static tabTutorial + #42, #924
static tabTutorial + #43, #3584
static tabTutorial + #44, #tutT3
static tabTutorial + #45, #935
static tabTutorial + #46, #0
static tabTutorial + #47, #tutA3
static tabTutorial + #48, #945
static tabTutorial + #49, #3584
static tabTutorial + #50, #tutT4
static tabTutorial + #51, #949
static tabTutorial + #52, #0
static tabTutorial + #53, #tutA4
static tabTutorial + #54, #964
static tabTutorial + #55, #3584
static tabTutorial + #56, #tutT5
static tabTutorial + #57, #975
static tabTutorial + #58, #0
static tabTutorial + #59, #tutA5
static tabTutorial + #60, #65535          ; fim da tabela
glfTutorial : var #13
static glfTutorial + #0, #204
static glfTutorial + #1, #20
static glfTutorial + #2, #2816
static glfTutorial + #3, #324
static glfTutorial + #4, #36
static glfTutorial + #5, #3328
static glfTutorial + #6, #444
static glfTutorial + #7, #52
static glfTutorial + #8, #2048
static glfTutorial + #9, #564
static glfTutorial + #10, #68
static glfTutorial + #11, #2304
static glfTutorial + #12, #65535          ; fim da tabela
tutEnter  : string "APERTE ENTER PARA JOGAR"

fim1 : string "100 MIL HABITANTES"
fim2 : string "EM     DIAS"
fimP1 : string "SEU MANDATO ACABOU"
fimP2 : string "DIA 999 COM        HABITANTES"
fim3 : string "APERTE ENTER PARA JOGAR DE NOVO"

; ============================================================================
;  Programa principal
; ============================================================================
main:
    loadn r0, #32764            ; pilha do zero (o R reinicia daqui)
    mov sp, r0                  ; aponta a pilha
    call TelaInicio             ; mostra a tela de titulo
    call NovoJogo               ; zera o estado do jogo
    call DesenhaTudo            ; monta a tela do jogo

Laco:
    inchar r0                   ; 255 = nenhuma tecla
    loadn r1, #255              ; codigo de nenhuma tecla
    cmp r0, r1
    jeq Laco_semTecla           ; sem tecla, pula o tratamento
    call TrataTecla             ; executa o comando da tecla
Laco_semTecla:
    call Espera                 ; atraso da volta
    call Pisca                  ; cursor piscando
    call AnimaSeta              ; seta apagada volta depois
    load r0, voltas             ; conta mais uma volta
    inc r0
    store voltas, r0
    load r1, voltasPorSub       ; voltas por segundo
    load r2, acelerado          ; acelerado: 1 s vira 1/4 de s
    loadn r3, #0                ; compara com zero
    cmp r2, r3
    jeq Laco_conta
    shiftr0 r1, #2              ; acelerado: divide o limite por 4
Laco_conta:
    cmp r0, r1                  ; ainda nao completou 1 s
    jle Laco_fim
    loadn r0, #0                ; reinicia a contagem de voltas
    store voltas, r0
    call Subtick                ; avanca 1 s de jogo
Laco_fim:
    load r0, resultado          ; le se o jogo acabou
    loadn r1, #0
    cmp r0, r1
    jeq Laco                    ; jogo em andamento, volta ao laco
    loadn r1, #1                ; 1 = vitoria
    cmp r0, r1
    jne Laco_perdeu             ; nao e vitoria, foi derrota
    call PiscaVitoria           ; pisca a populacao
    loadn r0, #somVitoria       ; toca melodia de vitoria
    call Som
    jmp Laco_telaFim            ; pula a derrota
Laco_perdeu:
    loadn r0, #somDerrota       ; toca melodia de derrota
    call Som
Laco_telaFim:
    call TelaFim                ; mostra a tela final
    jmp main                    ; recomeca do titulo

; ----------------------------------------------------------------------------
;  Espera: atraso curto em cada volta do laco principal
; ----------------------------------------------------------------------------
Espera:
    push r0                     ; salva registradores
    load r0, esperaN            ; carrega o tamanho do atraso
Espera_loop:
    dec r0                      ; conta ate zero
    jnz Espera_loop
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Som: r0 = melodia (trincas frequencia, duracao, onda; termina em 0)
; ----------------------------------------------------------------------------
Som:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    loadn r4, #0                ; zero marca o fim da melodia
Som_loop:
    loadi r1, r0                ; frequencia
    cmp r1, r4
    jeq Som_fim                 ; fim da melodia
    inc r0                      ; proxima palavra
    loadi r2, r0                ; duracao
    inc r0
    loadi r3, r0                ; onda
    inc r0
    sound r1, r2, r3            ; toca a nota
    jmp Som_loop
Som_fim:
    pop r4                      ; restaura registradores
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; EsperaVoltas: r0 = voltas de Espera (16100 = 1 s)
EsperaVoltas:
    push r0                     ; salva registradores
EsperaVoltas_loop:
    call Espera                 ; espera uma volta
    dec r0
    jnz EsperaVoltas_loop
    pop r0
    rts

; PiscaVitoria: a populacao pisca em amarelo por ~2 s antes da tela final
PiscaVitoria:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    loadn r2, #4                ; 4 piscadas de 0,5 s
PiscaVitoria_loop:
    load r0, popul              ; le a populacao
    loadn r1, #54               ; coluna 54 da linha do painel
    loadn r3, #3840             ; apagada (preto)
    call ImprimeNum0            ; apaga o numero
    loadn r0, #4025             ; 0,25 s
    call EsperaVoltas
    load r0, popul              ; le a populacao
    loadn r3, #2816             ; acesa (amarelo)
    call ImprimeNum0            ; reescreve o numero em amarelo
    loadn r0, #4025
    call EsperaVoltas
    dec r2                      ; proxima piscada
    jnz PiscaVitoria_loop
    pop r3                      ; restaura registradores
    pop r2
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  AnimaSeta: conta o tempo da seta apagada e, no fim, desenha as duas setas
; ----------------------------------------------------------------------------
AnimaSeta:
    push r0                     ; salva registradores
    push r1
    load r0, setaVoltas         ; le o contador da seta
    loadn r1, #0
    cmp r0, r1                  ; compara com zero
    jeq AnimaSeta_fim           ; contador parado, nada a fazer
    dec r0                      ; desconta uma volta
    store setaVoltas, r0
    jnz AnimaSeta_fim           ; ainda esta apagada
    call DesenhaSetas           ; tempo acabou, redesenha as setas
AnimaSeta_fim:
    pop r1                      ; restaura registradores
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Pisca: a cada voltasPisca voltas troca o cursor entre contorno e bloco
; ----------------------------------------------------------------------------
Pisca:
    push r0                     ; salva registradores
    push r1
    load r0, piscaVoltas        ; le o contador do pisca
    inc r0
    load r1, voltasPisca        ; le o limite de voltas
    cmp r0, r1
    jne Pisca_fim               ; ainda nao e hora de trocar
    load r0, cursorAceso        ; le o estado do cursor
    loadn r1, #1
    xor r0, r0, r1              ; inverte aceso e apagado
    store cursorAceso, r0
    load r0, sel                ; bloco selecionado
    call DesenhaBloco           ; redesenha para mostrar a troca
    loadn r0, #0                ; zera o contador
Pisca_fim:
    store piscaVoltas, r0       ; guarda o contador
    pop r1                      ; restaura registradores
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Subtick: conta 1 s; a cada 10 subticks (1 dia) faz uma atualizacao
; ----------------------------------------------------------------------------
Subtick:
    push r0                     ; salva registradores
    push r1
    push r2
    load r0, subtick            ; le o contador de segundos
    inc r0
    store subtick, r0
    loadn r1, #10               ; 10 segundos formam um dia
    cmp r0, r1
    jne Subtick_fim             ; o dia ainda nao acabou
    call Tick                   ; atualiza a cidade
Subtick_fim:
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  NovoJogo: zera o mapa, sorteia o terreno e poe os valores de partida
; ----------------------------------------------------------------------------
NovoJogo:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    loadn r0, #0                ; comeca no bloco 0
    loadn r1, #260              ; 260 blocos no mapa
    loadn r3, #0                ; valor zero para preencher
NovoJogo_zera:
    loadn r2, #tipo             ; endereco do tipo do bloco
    add r2, r2, r0
    storei r2, r3               ; bloco vazio
    loadn r2, #nivel
    add r2, r2, r0              ; endereco do nivel
    storei r2, r3
    loadn r2, #luz              ; endereco da luz
    add r2, r2, r0
    storei r2, r3               ; sem luz
    loadn r2, #terreno          ; tudo grama; GeraTerreno poe a terra
    add r2, r2, r0              ; endereco do terreno
    storei r2, r3
    inc r0
    cmp r0, r1                  ; termina nos 260 blocos
    jne NovoJogo_zera

    store popul, r3             ; zera os contadores e valores
    store subtick, r3
    store voltas, r3
    store resultado, r3
    store ferr, r3
    store piscaVoltas, r3
    store acelerado, r3
    store centavos, r3
    store apagaoAntes, r3
    loadn r0, #1                ; cursor comeca aceso
    store cursorAceso, r0
    loadn r0, #1                ; comeca no dia 1
    store dia, r0
    loadn r0, #500              ; dinheiro inicial
    store dinheiro, r0
    loadn r0, #129              ; selecao no meio do mapa
    store sel, r0

    call GeraTerreno            ; sorteia o terreno
    loadn r0, #1                ; a primeira usina sai de graca
    store usinaGratis, r0

    pop r3                      ; restaura registradores
    pop r2
    pop r1
    pop r0
    rts

; PoeBloco: r0 = bloco, r1 = tipo; nivel vira 1
PoeBloco:
    push r2                     ; salva registradores
    push r3
    loadn r2, #tipo             ; endereco do tipo
    add r2, r2, r0
    storei r2, r1               ; grava o tipo do bloco
    loadn r2, #nivel
    add r2, r2, r0              ; endereco do nivel
    loadn r3, #1
    storei r2, r3               ; grava nivel 1
    pop r3                      ; restaura registradores
    pop r2
    rts

; ----------------------------------------------------------------------------
;  DesenhaTudo: tela do jogo completa (painel fixo, mapa e valores)
; ----------------------------------------------------------------------------
DesenhaTudo:
    push r0                     ; salva registradores
    push r1
    push r2
    call ApagaTela              ; limpa a tela
    loadn r2, #0                ; cor branca do texto
    loadn r0, #40               ; linha 1 do painel
    loadn r1, #txtHudA
    call ImprimeStr             ; escreve a 1a linha do painel
    loadn r0, #120              ; linha 3 do painel
    loadn r1, #txtHudB
    call ImprimeStr             ; escreve a 2a linha do painel
    call DesenhaSetas           ; desenha as setas da roleta
    call Recalcula              ; recalcula o estado da cidade
    call DesenhaMapa            ; desenha os blocos
    call DesenhaHud             ; desenha o painel de valores
    call DesenhaRoleta          ; desenha a roleta de ferramentas
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

; DesenhaMapa: redesenha os 260 blocos
DesenhaMapa:
    push r0                     ; salva registradores
    push r1
    loadn r0, #0                ; comeca no bloco 0
    loadn r1, #260
DesenhaMapa_loop:
    call DesenhaBloco           ; desenha o bloco
    inc r0                      ; proximo bloco
    cmp r0, r1
    jne DesenhaMapa_loop        ; ate o ultimo bloco
    pop r1                      ; restaura registradores
    pop r0
    rts

; ----------------------------------------------------------------------------
;  DesenhaBloco: desenha o bloco r0 (2 x 2 caracteres)
;    cor: rosa se selecionado, cinza se esta sem luz, senao a cor do tipo
; ----------------------------------------------------------------------------
DesenhaBloco:
    push r0
    push r1                     ; salva registradores
    push r2
    push r3
    push r4
    push r5
    push r6

    ; r2 = posicao na tela do canto superior esquerdo
    ;    = 160 + (bloco / 20) * 80 + (bloco % 20) * 2   (mapa comeca na linha 4)
    loadn r1, #20               ; 20 blocos por linha
    div r2, r0, r1              ; linha do bloco
    mod r3, r0, r1              ; coluna do bloco
    loadn r1, #80
    mul r2, r2, r1              ; cada linha de blocos ocupa 80 posicoes
    add r2, r2, r3              ; soma a coluna
    add r2, r2, r3              ; soma de novo, cada bloco tem 2 colunas
    loadn r1, #160              ; o mapa comeca na linha 4
    add r2, r2, r1              ; soma o deslocamento do mapa

    loadn r1, #tipo
    add r1, r1, r0              ; endereco do tipo
    loadi r3, r1                ; r3 = tipo
    loadn r1, #nivel
    add r1, r1, r0              ; endereco do nivel
    loadi r4, r1                ; r4 = nivel
    loadn r1, #0                ; chao: o "nivel" e' o terreno (grama/terra)
    cmp r3, r1                  ; tipo 0 e chao
    jne DesenhaBloco_temNivel   ; nao e chao, usa o nivel
    loadn r1, #terreno
    add r1, r1, r0              ; endereco do terreno
    loadi r4, r1                ; nivel passa a ser o terreno
DesenhaBloco_temNivel:

    ; r5 = glifo + (tipo * 4 + nivel) * 4
    loadn r1, #4                ; 4 niveis por tipo
    mul r5, r3, r1              ; tipo vezes 4
    add r5, r5, r4              ; soma o nivel
    mul r5, r5, r1              ; cada glifo tem 4 caracteres
    loadn r1, #glifo
    add r5, r5, r1              ; endereco do glifo do bloco

    ; cor normal do bloco
    loadn r1, #corTipo          ; endereco da cor do tipo
    add r1, r1, r3
    loadi r6, r1                ; cor padrao do tipo
    loadn r1, #0                ; zero para comparar
    cmp r3, r1
    jne DesenhaBloco_predio     ; predio segue para checar a luz
    loadn r1, #corTerreno       ; chao: cor do terreno, nao depende de luz
    add r1, r1, r4              ; indexa pelo terreno
    loadi r6, r1
    jmp DesenhaBloco_cursor     ; chao nao checa luz
DesenhaBloco_predio:
    loadn r1, #luz
    add r1, r1, r0              ; endereco da luz
    loadi r1, r1
    loadn r4, #0                ; zero para comparar
    cmp r1, r4
    jne DesenhaBloco_cursor     ; tem luz, mantem a cor
    loadn r6, #1024             ; sem luz: azul marinho (apagado)

    ; cursor (quando aceso): cada caractere tem uma cor so, entao nao da para
    ; por um contorno branco por cima. No chao, uma borda preta e' recortada
    ; e o miolo fica na cor do terreno; no predio, o desenho acende em branco.
DesenhaBloco_cursor:
    load r1, sel                ; le a selecao
    cmp r0, r1                  ; e o bloco selecionado?
    jne DesenhaBloco_desenha    ; nao, desenha normal
    load r1, cursorAceso        ; le o estado do cursor
    loadn r4, #0
    cmp r1, r4                  ; cursor apagado, desenha normal
    jeq DesenhaBloco_desenha
    cmp r3, r4                  ; e chao?
    jne DesenhaBloco_acende     ; predio, acende em branco
    loadn r5, #glifoSel         ; chao com a borda recortada
    jmp DesenhaBloco_desenha    ; vai desenhar
DesenhaBloco_acende:
    loadn r6, #0                ; predio em branco

DesenhaBloco_desenha:
    mov r0, r2                  ; posicao na tela
    mov r1, r5                  ; glifo do bloco
    mov r2, r6                  ; cor do bloco
    call DesenhaGlifo           ; escreve os 4 caracteres

    pop r6                      ; restaura registradores
    pop r5
    pop r4
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  TrataTecla: r0 = tecla lida
;    setas do simulador: 14 esquerda, 15 direita, 16 cima, 17 baixo
; ----------------------------------------------------------------------------
TrataTecla:
    push r0
    push r1
    push r2

    loadn r1, #16               ; tecla seta cima
    cmp r0, r1
    jeq TrataTecla_cima         ; sobe a selecao
    loadn r1, #17               ; tecla seta baixo
    cmp r0, r1
    jeq TrataTecla_baixo
    loadn r1, #14               ; tecla seta esquerda
    cmp r0, r1
    jeq TrataTecla_esq
    loadn r1, #15               ; tecla seta direita
    cmp r0, r1
    jeq TrataTecla_dir

    loadn r1, #32               ; letra maiuscula vira minuscula (bit 5)
    or r0, r0, r1               ; forca minuscula

    loadn r1, #'w'              ; w sobe
    cmp r0, r1
    jeq TrataTecla_cima
    loadn r1, #'s'              ; s desce
    cmp r0, r1
    jeq TrataTecla_baixo
    loadn r1, #'a'              ; a vai para esquerda
    cmp r0, r1
    jeq TrataTecla_esq
    loadn r1, #'d'              ; d vai para direita
    cmp r0, r1
    jeq TrataTecla_dir
    loadn r1, #'j'              ; j roleta anterior
    cmp r0, r1
    jeq TrataTecla_ant
    loadn r1, #'k'              ; k roleta seguinte
    cmp r0, r1
    jeq TrataTecla_prox
    loadn r1, #32               ; espaco aplica a ferramenta
    cmp r0, r1
    jeq TrataTecla_aplica
    loadn r1, #'+'              ; + liga o tempo acelerado
    cmp r0, r1
    jeq TrataTecla_tempo
    loadn r1, #'r'              ; r reinicia o jogo
    cmp r0, r1
    jeq TrataTecla_reinicia
    jmp TrataTecla_fim          ; tecla sem funcao

TrataTecla_reinicia:            ; R: reinicio total, volta a tela de titulo
    loadn r0, #somReset         ; toca o som de reinicio
    call Som
    jmp main                    ; volta ao inicio

TrataTecla_cima:
    call MoveCima               ; move a selecao para cima
    jmp TrataTecla_fim
TrataTecla_baixo:
    call MoveBaixo              ; move a selecao para baixo
    jmp TrataTecla_fim
TrataTecla_esq:
    call MoveEsq                ; move a selecao para a esquerda
    jmp TrataTecla_fim
TrataTecla_dir:
    call MoveDir                ; move a selecao para a direita
    jmp TrataTecla_fim
TrataTecla_ant:
    load r0, ferr               ; ferr = (ferr + 5) % 6
    loadn r1, #5
    add r0, r0, r1              ; soma 5
    loadn r1, #6
    mod r0, r0, r1              ; modulo 6, volta ao fim da roleta
    store ferr, r0              ; guarda a ferramenta
    call DesenhaRoleta          ; redesenha a roleta
    loadn r0, #131              ; seta da esquerda some por um instante
    call ApagaSeta              ; apaga a seta no bloco
    loadn r0, #somRoletaEsq     ; som de roleta para esquerda
    call Som
    jmp TrataTecla_fim
TrataTecla_prox:
    load r0, ferr               ; ferr = (ferr + 1) % 6
    inc r0
    loadn r1, #6
    mod r0, r0, r1              ; modulo 6, volta ao inicio da roleta
    store ferr, r0              ; guarda a ferramenta
    call DesenhaRoleta          ; redesenha a roleta
    loadn r0, #144              ; seta da direita some por um instante
    call ApagaSeta              ; apaga a seta no bloco
    loadn r0, #somRoletaDir     ; som de roleta para direita
    call Som
    jmp TrataTecla_fim
TrataTecla_aplica:
    call Aplica                 ; aplica a ferramenta no bloco
    jmp TrataTecla_fim
TrataTecla_tempo:
    load r0, acelerado          ; liga/desliga o tempo acelerado
    loadn r1, #1
    xor r0, r0, r1
    store acelerado, r0         ; guarda o estado
    call DesenhaDia             ; atualiza o indicador do dia
    loadn r1, #somAceleraOn     ; som de ligar ou de desligar
    load r0, acelerado          ; le o estado do tempo
    loadn r2, #0
    cmp r0, r2                  ; compara com zero
    jne TrataTecla_somTempo     ; acelerado, mantem o som de ligar
    loadn r1, #somAceleraOff
TrataTecla_somTempo:
    mov r0, r1                  ; r0 recebe a melodia
    call Som                    ; toca o som
TrataTecla_fim:
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Movimento da selecao. NovaSel troca a selecao para r1 e redesenha os dois
;  blocos.
; ----------------------------------------------------------------------------
MoveCima:
    push r0                     ; salva registradores
    push r1
    load r0, sel                ; r0 = bloco selecionado
    loadn r1, #20               ; largura da grade
    cmp r0, r1                  ; esta na linha de cima?
    jle MoveCima_fim            ; ja esta na primeira linha
    sub r1, r0, r1              ; destino = um bloco acima
    call NovaSel                ; move a selecao
MoveCima_fim:
    pop r1                      ; restaura registradores
    pop r0
    rts

MoveBaixo:
    push r0                     ; salva registradores
    push r1
    load r0, sel                ; r0 = bloco selecionado
    loadn r1, #240              ; inicio da ultima linha
    cmp r0, r1                  ; esta na linha de baixo?
    jeg MoveBaixo_fim           ; ja esta na ultima linha
    loadn r1, #20               ; largura da grade
    add r1, r0, r1              ; destino = um bloco abaixo
    call NovaSel                ; move a selecao
MoveBaixo_fim:
    pop r1                      ; restaura registradores
    pop r0
    rts

MoveEsq:
    push r0                     ; salva registradores
    push r1
    push r2
    load r0, sel                ; r0 = bloco selecionado
    loadn r1, #20               ; largura da grade
    mod r2, r0, r1              ; r2 = coluna atual
    loadn r1, #0                ; coluna zero
    cmp r2, r1                  ; esta na borda esquerda?
    jeq MoveEsq_fim             ; ja esta na primeira coluna
    mov r1, r0                  ; destino = bloco da esquerda
    dec r1
    call NovaSel                ; move a selecao
MoveEsq_fim:
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

MoveDir:
    push r0                     ; salva registradores
    push r1
    push r2
    load r0, sel                ; r0 = bloco selecionado
    loadn r1, #20               ; largura da grade
    mod r2, r0, r1              ; r2 = coluna atual
    loadn r1, #19               ; ultima coluna
    cmp r2, r1                  ; esta na borda direita?
    jeq MoveDir_fim             ; ja esta na ultima coluna
    mov r1, r0                  ; destino = bloco da direita
    inc r1
    call NovaSel                ; move a selecao
MoveDir_fim:
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

; NovaSel: r0 = selecao antiga, r1 = selecao nova
NovaSel:
    push r0                     ; salva registradores
    push r2
    store sel, r1               ; grava a nova selecao
    loadn r2, #1                ; cursor aparece na hora e recomeca a piscar
    store cursorAceso, r2       ; marca cursor aceso
    loadn r2, #0
    store piscaVoltas, r2       ; zera contagem do pisca
    call DesenhaBloco           ; antiga volta a cor normal
    mov r0, r1                  ; r0 = bloco novo
    call DesenhaBloco           ; nova com o contorno
    pop r2                      ; restaura registradores
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Aplica: executa a acao da roleta no bloco selecionado. Se nao der (lote
;  ocupado, vazio, sem dinheiro, usina grande travada), nao faz nada: o preco
;  em vermelho no painel ja avisa.
; ----------------------------------------------------------------------------
Aplica:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4

    load r0, sel                ; r0 = bloco selecionado
    loadn r1, #tipo             ; base do vetor de tipos
    add r1, r1, r0              ; endereco do tipo do bloco
    loadi r2, r1                ; r2 = tipo atual do bloco
    load r3, ferr               ; r3 = ferramenta da roleta
    loadn r4, #5                ; codigo da demolicao
    cmp r3, r4                  ; ferramenta eh demolir?
    jeq Aplica_demolir

    ; construir: so em bloco vazio
    loadn r4, #0
    cmp r2, r4
    jne Aplica_falha            ; ocupado: nao constroi
    inc r3                      ; r3 = tipo novo (ferr + 1)
    loadn r4, #5
    cmp r3, r4
    jne Aplica_preco            ; nao eh usina grande: segue
    load r4, popul                ; usina grande pede 20 mil habitantes
    loadn r2, #2000
    cmp r4, r2                  ; populacao suficiente?
    jle Aplica_falha            ; falta populacao: falha
Aplica_preco:
    push r0                     ; salva bloco
    mov r0, r3                  ; r0 = tipo a construir
    call Preco                  ; consulta o preco
    mov r4, r0                  ; r4 = preco atual
    pop r0                      ; restaura bloco
Aplica_paga:
    load r2, dinheiro           ; r2 = dinheiro atual
    cmp r2, r4                  ; tem dinheiro?
    jle Aplica_falha            ; sem dinheiro: falha
    sub r2, r2, r4              ; desconta o preco
    store dinheiro, r2          ; grava o saldo
    mov r1, r3                  ; r1 = tipo novo
    call PoeBloco               ; coloca o bloco no mapa
    loadn r1, #4                ; usou a usina de graca
    cmp r3, r1                  ; foi usina pequena?
    jne Aplica_somTipo          ; nao: segue
    loadn r1, #0
    store usinaGratis, r1       ; consome a usina gratis
Aplica_somTipo:
    push r0                     ; salva bloco
    loadn r0, #somTipo          ; som de construir, um por tipo
    add r0, r0, r3              ; indice do som do tipo
    loadi r0, r0                ; r0 = nota do som
    call Som                    ; toca o som
    pop r0                      ; restaura bloco
    jmp Aplica_redesenha        ; vai redesenhar

Aplica_demolir:
    loadn r4, #0
    cmp r2, r4
    jeq Aplica_falha            ; bloco vazio: nada a demolir
    loadn r4, #custo            ; devolve metade do custo
    add r4, r4, r2              ; indice do custo do tipo
    loadi r1, r4                ; r1 = custo do tipo
    loadn r4, #2
    div r1, r1, r4              ; r1 = metade do custo
    push r0                     ; salva bloco
    load r0, dinheiro           ; r0 = dinheiro
    call SomaSat                ; soma o reembolso com saturacao
    store dinheiro, r0          ; grava o saldo
    pop r0                      ; restaura bloco
    loadn r1, #tipo             ; base do vetor de tipos
    add r1, r1, r0
    loadn r4, #0                ; tipo vazio
    storei r1, r4               ; esvazia o bloco
    loadn r1, #nivel            ; base do vetor de niveis
    add r1, r1, r0
    storei r1, r4               ; zera o nivel
    push r0                     ; salva bloco
    loadn r0, #somDemole        ; som de demolir
    call Som                    ; toca o som
    pop r0                      ; restaura bloco

Aplica_redesenha:
    call Recalcula              ; recalcula energia e totais
    call DesenhaBloco           ; redesenha o bloco alterado
    call DesenhaHud             ; atualiza o painel
    jmp Aplica_fim              ; vai ao fim

Aplica_falha:                   ; nao deu para construir/demolir
    push r0                     ; salva bloco
    loadn r0, #somErro          ; som de erro
    call Som                    ; toca o som
    pop r0                      ; restaura bloco

Aplica_fim:
    pop r4                      ; restaura registradores
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Recalcula: producao, consumo e totais de casas, servico e empregos.
;    Os blocos sao atendidos em ordem (de cima para baixo, da esquerda para a
;    direita) enquanto houver energia; os que sobram ficam sem luz. Bloco que
;    muda de estado de luz e' redesenhado.
; ----------------------------------------------------------------------------
Recalcula:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    push r5
    push r6
    push r7

    loadn r0, #0                ; zera os totais
    store prod, r0
    store cons, r0
    store apagao, r0
    store totR, r0
    store totC, r0
    store totI, r0
    store eR, r0
    store eC, r0
    store eI, r0
    store candR, r0
    store candC, r0
    store candI, r0
    loadn r2, #qtd              ; base do vetor de contagem
    storei r2, r0               ; zera qtd do vazio
    inc r2
    storei r2, r0               ; zera qtd da casa
    inc r2
    storei r2, r0
    inc r2
    storei r2, r0
    inc r2
    storei r2, r0
    inc r2
    storei r2, r0

    ; 1a passada: energia produzida e quantos blocos de cada tipo
    loadn r1, #0                ; r1 = indice do bloco
    loadn r7, #260              ; total de blocos
Recalcula_prod:
    loadn r2, #tipo             ; base do vetor de tipos
    add r2, r2, r1
    loadi r3, r2                ; r3 = tipo do bloco
    loadn r2, #qtd              ; qtd[tipo]++
    add r2, r2, r3              ; endereco de qtd do tipo
    loadi r4, r2
    inc r4
    storei r2, r4               ; grava a contagem
    loadn r4, #40               ; producao da usina pequena
    loadn r2, #4                ; codigo da usina pequena
    cmp r3, r2
    jeq Recalcula_somaProd      ; eh usina pequena: soma
    loadn r4, #300              ; producao da usina grande
    loadn r2, #5                ; codigo da usina grande
    cmp r3, r2
    jne Recalcula_prodProx      ; nao produz: pula
Recalcula_somaProd:
    load r2, prod               ; r2 = producao acumulada
    add r2, r2, r4
    store prod, r2              ; grava a producao
Recalcula_prodProx:
    inc r1                      ; proximo bloco
    cmp r1, r7                  ; chegou ao fim?
    jne Recalcula_prod

    ; 2a passada: distribui a energia. r0 = energia ja entregue
    loadn r0, #0                ; nenhuma energia entregue
    loadn r1, #0                ; comeca no primeiro bloco
Recalcula_bloco:
    loadn r2, #tipo             ; base do vetor de tipos
    add r2, r2, r1
    loadi r3, r2                ; r3 = tipo
    loadn r6, #1                ; r6 = luz nova (vazio e usina contam como 1)
    loadn r2, #0                ; tipo vazio
    cmp r3, r2
    jeq Recalcula_grava         ; vazio: so grava a luz
    loadn r2, #4                ; primeira usina
    cmp r3, r2
    jeg Recalcula_grava         ; usina: so grava a luz

    loadn r2, #nivel
    add r2, r2, r1              ; endereco do nivel do bloco
    loadi r4, r2                ; r4 = nivel
    loadn r2, #4                ; r5 = energia[tipo * 4 + nivel]
    mul r5, r3, r2
    add r5, r5, r4
    loadn r2, #energia          ; base da tabela de energia
    add r5, r5, r2              ; endereco da energia do bloco
    loadi r5, r5

    load r2, cons               ; demanda total
    add r2, r2, r5
    store cons, r2

    add r2, r0, r5              ; cabe na producao?
    load r6, prod               ; r6 = producao total
    cmp r2, r6
    loadn r6, #0                ; assume sem luz
    jgr Recalcula_grava         ; nao cabe: fica sem luz
    mov r0, r2                  ; atende o bloco: soma entrega
    loadn r6, #1                ; bloco tem luz

    push r0                     ; tot[tipo] += capNivel[nivel] (saturado)
    push r1
    loadn r2, #totR             ; base dos totais
    add r2, r2, r3              ; indice do tipo
    dec r2                      ; ajusta indice (tipo 1 = casa)
    loadi r0, r2                ; r0 = total atual
    loadn r1, #capNivel         ; base da capacidade por nivel
    add r1, r1, r4              ; capacidade do nivel
    loadi r1, r1                ; r1 = capacidade
    call SomaSat
    storei r2, r0               ; grava o total
    pop r1
    pop r0

    loadn r2, #eR               ; e[tipo] += energia
    add r2, r2, r3              ; ajusta indice do tipo
    dec r2
    loadi r7, r2                ; r7 = energia acumulada
    add r7, r7, r5
    storei r2, r7               ; grava a energia

    loadn r2, #3                ; nivel < 3: candidato a subir
    cmp r4, r2                  ; ja eh nivel maximo?
    jeq Recalcula_grava         ; nivel maximo: nao eh candidato
    loadn r2, #candR            ; base dos candidatos
    add r2, r2, r3
    dec r2                      ; ajusta indice do tipo
    loadi r7, r2
    inc r7                      ; soma um candidato
    storei r2, r7               ; grava os candidatos

Recalcula_grava:
    loadn r2, #luz              ; base do vetor de luz
    add r2, r2, r1
    loadi r7, r2                ; r7 = luz atual
    cmp r7, r6                  ; mudou?
    jeq Recalcula_prox          ; nao mudou: segue
    storei r2, r6               ; mudou: grava e redesenha
    push r0                     ; salva r0
    mov r0, r1                  ; r0 = bloco a redesenhar
    call DesenhaBloco           ; redesenha o bloco
    pop r0                      ; restaura r0
Recalcula_prox:
    inc r1                      ; proximo bloco
    loadn r7, #260              ; total de blocos
    cmp r1, r7                  ; chegou ao fim?
    jne Recalcula_bloco

    load r0, cons               ; r0 = consumo
    load r1, prod               ; r1 = producao
    cmp r0, r1                  ; consumo cabe na producao?
    jel Recalcula_fim           ; sim: sem apagao
    loadn r0, #1                ; consumo passa da producao
    store apagao, r0            ; liga o apagao

Recalcula_fim:
    pop r7                      ; restaura registradores
    pop r6
    pop r5
    pop r4
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Tick: uma atualizacao da cidade (a cada 10 s)
;    1. populacao anda em direcao a min(casas, servico, empregos)
;    2. quem esta ocupado paga a luz: receita = 3 * energia * ocupacao
;    3. sem apagao, tipo com 80% de ocupacao sobe 40% dos seus blocos de nivel
; ----------------------------------------------------------------------------
Tick:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    push r5
    push r6
    push r7

    call Recalcula              ; recalcula totais e consumo
    loadn r0, #0                ; zera a flag de bloco que subiu
    store subiu, r0

    ; r0 = sustentavel = min(totR, totC + totI / 10, totI)
    ; (a industria atrai um pouco de gente mesmo sem comercio: quem vem
    ; atras de emprego; 10% dos empregos contam como servico)
    load r0, totI               ; r0 = empregos da industria
    loadn r1, #10               ; 10% dos empregos
    div r1, r0, r1              ; r1 = totI / 10
    load r0, totC               ; r0 = total de comercio
    call SomaSat                ; r0 = totC + totI / 10
    mov r1, r0                  ; r1 = servico
    load r0, totR               ; r0 = total residencial
    cmp r1, r0                  ; minimo entre servico e residencial
    jeg Tick_min2               ; r0 ja e o menor
    mov r0, r1                  ; servico e o menor
Tick_min2:
    load r1, totI               ; r1 = empregos da industria
    cmp r1, r0                  ; compara com o minimo atual
    jeg Tick_pop                ; r0 ja e o menor
    mov r0, r1                  ; industria e o menor

Tick_pop:
    load r1, popul              ; r1 = populacao atual
    cmp r1, r0                  ; populacao contra sustentavel
    jeg Tick_sai                ; acima do sustentavel gente sai
    sub r2, r0, r1              ; chega metade do que falta (no minimo 1)
    loadn r3, #2
    div r2, r2, r3
    loadn r3, #0                ; garante minimo de 1
    cmp r2, r3
    jne Tick_chega
    loadn r2, #1                ; chega pelo menos 1
Tick_chega:
    add r1, r1, r2              ; soma os que chegaram
    jmp Tick_popOk              ; pula a saida
Tick_sai:
    sub r2, r1, r0              ; sai um quarto do excesso
    loadn r3, #4                ; um quarto do excesso
    div r2, r2, r3
    sub r1, r1, r2              ; tira os que sairam
    loadn r3, #0                ; saiu gente: som triste curto
    cmp r2, r3                  ; ninguem saiu
    jeq Tick_popOk              ; sem som se ninguem saiu
    push r0                     ; preserva r0 para o som
    loadn r0, #somSaiGente      ; r0 = som de saida
    call Som                    ; toca o som
    pop r0
Tick_popOk:
    store popul, r1             ; grava a nova populacao

    ; receita em dezesseis avos de real: soma de energia * ocupacao (em
    ; dezesseis avos) de cada tipo, vezes a tarifa 3. O que nao fecha $1
    ; fica guardado em "centavos" para os dias seguintes.
    loadn r7, #0                ; r7 = receita (dezesseis avos)
    loadn r6, #0                ; r6 = tipo - 1
Tick_rec:
    loadn r2, #totR             ; base dos totais por tipo
    add r2, r2, r6              ; endereco do total do tipo
    loadi r2, r2                ; r2 = total do tipo
    loadn r3, #0
    cmp r2, r3
    jeq Tick_recProx            ; tipo sem predios, pula
    load r1, popul                ; r1 = min(pop, total)
    cmp r1, r2                  ; limita a populacao ao total
    jel Tick_ocup               ; populacao menor, usa ela
    mov r1, r2                  ; usa o total
Tick_ocup:
    loadn r3, #4096             ; evita estourar 16 bits em r1 * 16
    cmp r2, r3                  ; total grande
    jeg Tick_ocupGrande         ; usa a divisao por 16 antes
    loadn r3, #16               ; ocupacao em dezesseis avos
    mul r1, r1, r3              ; populacao * 16
    div r1, r1, r2              ; divide pelo total
    jmp Tick_ocupOk             ; pula o caso grande
Tick_ocupGrande:
    loadn r3, #16               ; escala em dezesseis avos
    div r3, r2, r3              ; r3 = total / 16
    div r1, r1, r3              ; populacao / (total / 16)
Tick_ocupOk:
    loadn r3, #16               ; teto da ocupacao
    cmp r1, r3                  ; ocupacao contra o teto
    jel Tick_ocupMax            ; dentro do teto
    mov r1, r3                  ; limita a 16
Tick_ocupMax:
    loadn r2, #eR               ; base da energia por tipo
    add r2, r2, r6              ; endereco da energia do tipo
    loadi r2, r2                ; r2 = energia do tipo
    mul r1, r1, r2              ; energia * ocupacao
    mov r0, r7                  ; r0 = receita acumulada
    call SomaSat                ; soma a energia * ocupacao
    mov r7, r0                  ; guarda a receita
Tick_recProx:
    inc r6                      ; proximo tipo
    loadn r3, #3
    cmp r6, r3
    jne Tick_rec                ; repete para os 3 tipos

    mov r0, r7                  ; r0 = 3 * receita (saturado)
    mov r1, r7                  ; r1 = receita
    call SomaSat                ; r0 = 2 * receita
    call SomaSat                ; r0 = 3 * receita
    load r1, centavos           ; + o que sobrou dos dias anteriores
    call SomaSat                ; soma os centavos
    loadn r1, #16               ; dezesseis avos por real
    mod r2, r0, r1              ; r2 = resto
    store centavos, r2          ; o resto fica para o proximo dia
    div r1, r0, r1              ; reais inteiros
    load r0, dinheiro           ; r0 = dinheiro atual
    call SomaSat                ; soma a receita em reais
    store dinheiro, r0          ; grava o dinheiro

    ; crescimento
    load r0, apagao             ; r0 = flag de apagao
    loadn r1, #0
    cmp r0, r1
    jne Tick_fimCidade          ; apagao: nada cresce (a energia ja fica vermelha)
    loadn r6, #0                ; r6 = indice do tipo, comeca em 0
Tick_cresce:
    loadn r2, #totR
    add r2, r2, r6              ; endereco do total do tipo
    loadi r2, r2                ; r2 = total do tipo
    loadn r3, #0
    cmp r2, r3
    jeq Tick_cresceProx         ; tipo sem predios, pula
    loadn r3, #5                ; limiar = total - total / 5 (80%)
    div r3, r2, r3              ; r3 = total / 5
    sub r3, r2, r3              ; r3 = limiar de 80%
    load r1, popul              ; r1 = populacao
    cmp r1, r3                  ; populacao contra o limiar
    jle Tick_cresceProx         ; nao passa de 80%, nao cresce
    loadn r2, #candR            ; base dos candidatos
    add r2, r2, r6              ; endereco dos candidatos
    loadi r1, r2                ; r1 = candidatos
    loadn r3, #0
    cmp r1, r3
    jeq Tick_cresceProx         ; sem candidatos, pula
    loadn r3, #2                ; quantos sobem = candidatos * 2 / 5 (min 1)
    mul r1, r1, r3              ; candidatos * 2
    loadn r3, #5
    div r1, r1, r3              ; r1 = candidatos * 2 / 5
    loadn r3, #0                ; garante minimo de 1
    cmp r1, r3
    jne Tick_sobe
    loadn r1, #1                ; sobe pelo menos 1
Tick_sobe:
    mov r0, r6                  ; r0 = tipo da cidade (1 a 3)
    inc r0
    call SobeNivel              ; sobe blocos desse tipo
Tick_cresceProx:
    inc r6                      ; proximo tipo
    loadn r3, #3
    cmp r6, r3
    jne Tick_cresce
    call Recalcula              ; atualiza totais apos crescer
    load r0, subiu              ; algum bloco cresceu: som curto
    loadn r1, #0                ; zero se nada subiu
    cmp r0, r1
    jeq Tick_fimCidade          ; nada subiu, sem som
    loadn r0, #somNivel         ; r0 = som de nivel
    call Som                    ; toca o som

Tick_fimCidade:
    load r0, apagao             ; apagao comecou agora: som de alerta
    load r1, apagaoAntes        ; r1 = apagao do dia anterior
    store apagaoAntes, r0       ; lembra para o proximo dia
    loadn r2, #1                ; r2 = apagao ligado
    cmp r0, r2
    jne Tick_dia                ; sem apagao, sem alerta
    cmp r1, r2                  ; apagao anterior ligado
    jeq Tick_dia                ; ja estava em apagao
    loadn r0, #somApagao        ; r0 = som de alerta
    call Som                    ; toca o som
Tick_dia:
    load r0, dia                ; cada atualizacao e' um dia
    inc r0                      ; avanca o dia
    store dia, r0               ; grava o dia
    load r0, popul              ; r0 = populacao
    loadn r1, #10000            ; meta de populacao
    cmp r0, r1
    jle Tick_prazo              ; meta nao atingida
    loadn r0, #1                ; resultado 1 = vitoria
    store resultado, r0         ; grava o resultado
    jmp Tick_hud                ; pula o teste de prazo
Tick_prazo:
    load r0, dia                ; dia 999 sem a meta: acabou o prazo
    loadn r1, #999              ; ultimo dia
    cmp r0, r1
    jle Tick_hud                ; ainda ha prazo
    loadn r0, #2                ; resultado 2 = derrota
    store resultado, r0         ; grava o resultado
Tick_hud:
    loadn r0, #0                ; zera o subtick
    store subtick, r0
    call DesenhaHud             ; atualiza o painel
    pop r7                      ; restaura registradores
    pop r6
    pop r5
    pop r4
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; SobeNivel: r0 = tipo, r1 = quantos blocos sobem. Percorre o mapa em ordem
; e sobe um nivel nos blocos desse tipo com luz e nivel < 3.
SobeNivel:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    push r5
    loadn r2, #0                ; r2 = indice do bloco
SobeNivel_loop:
    loadn r3, #tipo             ; base do tipo de cada bloco
    add r3, r3, r2              ; endereco do bloco
    loadi r3, r3                ; r3 = tipo do bloco
    cmp r3, r0                  ; e o tipo pedido
    jne SobeNivel_prox          ; outro tipo, pula
    loadn r3, #luz              ; base da luz
    add r3, r3, r2
    loadi r3, r3                ; r3 = luz do bloco
    loadn r4, #0
    cmp r3, r4                  ; bloco tem luz
    jeq SobeNivel_prox          ; sem luz, pula
    loadn r3, #nivel            ; base dos niveis
    add r3, r3, r2              ; endereco do nivel
    loadi r4, r3                ; r4 = nivel atual
    loadn r5, #3                ; nivel maximo
    cmp r4, r5
    jeq SobeNivel_prox          ; ja no maximo, pula
    inc r4                      ; sobe um nivel
    storei r3, r4               ; grava o novo nivel
    push r0                     ; preserva o tipo
    mov r0, r2                  ; r0 = bloco
    call DesenhaBloco           ; redesenha o bloco
    loadn r0, #1
    store subiu, r0             ; marca que algum bloco subiu
    pop r0
    dec r1                      ; um a menos para subir
    jz SobeNivel_fim            ; cota cumprida, termina
SobeNivel_prox:
    inc r2                      ; proximo bloco
    loadn r3, #260              ; total de blocos do mapa
    cmp r2, r3
    jne SobeNivel_loop          ; repete ate o fim do mapa
SobeNivel_fim:
    pop r5                      ; restaura registradores
    pop r4
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Painel
; ----------------------------------------------------------------------------
; DesenhaHud: numeros do painel (linha 0). Energia em vermelho no apagao.
DesenhaHud:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r5

    loadn r3, #0                ; cor branca
    load r0, dinheiro           ; r0 = dinheiro
    loadn r1, #45               ; posicao do dinheiro na tela
    loadn r2, #5                ; 5 digitos
    call ImprimeNum             ; imprime o dinheiro
    load r0, iconePessoa        ; pessoinha branca no lugar de "POP"
    loadn r1, #48
    outchar r0, r1              ; desenha o icone
    load r0, popul              ; r0 = populacao
    loadn r1, #54               ; posicao da populacao
    call ImprimeNum0            ; imprime a populacao

    load r0, iconeRaio          ; raio amarelo no lugar de "LUZ"
    loadn r1, #2816             ; cor amarela
    add r0, r0, r1              ; icone do raio amarelo
    loadn r1, #60               ; posicao do raio
    outchar r0, r1              ; desenha o raio
    load r0, apagao             ; r0 = flag de apagao
    loadn r1, #0
    cmp r0, r1
    jeq DesenhaHud_energia      ; sem apagao, cor branca
    loadn r3, #2304             ; cor vermelha
DesenhaHud_energia:
    load r0, cons               ; r0 = consumo
    loadn r1, #65               ; posicao do consumo
    loadn r2, #4                ; 4 digitos
    call ImprimeNum             ; imprime o consumo
    load r0, prod               ; r0 = producao
    loadn r1, #70               ; posicao da producao
    call ImprimeNum             ; imprime a producao
    call DesenhaDia             ; desenha o dia
    call DesenhaRoleta          ; o preco muda de cor com o dinheiro

    pop r5                      ; restaura registradores
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; DesenhaDia: dia com 3 digitos no fim da linha 1 (amarelo se acelerado)
DesenhaDia:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    loadn r3, #0                ; cor branca
    load r0, acelerado          ; r0 = flag de aceleracao
    cmp r0, r3
    jeq DesenhaDia_imprime      ; normal, fica branco
    loadn r3, #2816             ; cor amarela
DesenhaDia_imprime:
    load r0, dia                ; r0 = dia
    loadn r1, #79               ; posicao do dia
    loadn r2, #3                ; 3 digitos
    call ImprimeNum             ; imprime o dia
    pop r3                      ; restaura registradores
    pop r2
    pop r1
    pop r0
    rts

; Preco: r0 = tipo (0 a 5) -> r0 = preco atual = custo + aumento * quantos
; desse tipo ja existem no mapa (demolir baixa o preco de novo). A primeira
; usina pequena e' de graca.
Preco:
    push r1                     ; salva registradores
    push r2
    loadn r1, #4                ; tipo 4 = usina pequena
    cmp r0, r1
    jne Preco_conta             ; outro tipo, preco normal
    load r1, usinaGratis        ; r1 = flag da usina gratis
    loadn r2, #0
    cmp r1, r2
    jeq Preco_conta             ; ja usou, preco normal
    loadn r0, #0                ; primeira usina, preco zero
    jmp Preco_fim               ; vai ao fim
Preco_conta:
    loadn r1, #aumento          ; base do aumento por tipo
    add r1, r1, r0              ; endereco do aumento
    loadi r1, r1                ; r1 = aumento
    loadn r2, #qtd              ; base das quantidades
    add r2, r2, r0              ; endereco da quantidade
    loadi r2, r2                ; r2 = quantos existem
    mul r1, r1, r2              ; aumento * quantidade
    loadn r2, #custo            ; base dos custos
    add r2, r2, r0              ; endereco do custo
    loadi r0, r2                ; r0 = preco inicial
    call SomaSat                ; + preco inicial
Preco_fim:
    pop r2                      ; restaura registradores
    pop r1
    rts

; DesenhaRoleta: nome e preco da acao escolhida (linha 3). O preco fica
; vermelho quando nao da para construir (falta dinheiro ou a usina grande
; ainda esta travada).
DesenhaRoleta:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    load r0, ferr               ; r0 = acao escolhida
    loadn r1, #13               ; 13 caracteres por nome
    mul r1, r0, r1              ; deslocamento do nome
    loadn r2, #nomes            ; base dos nomes
    add r1, r1, r2              ; r1 = endereco do nome
    loadn r0, #132              ; posicao do nome na tela
    loadn r2, #2816             ; amarelo
    call ImprimeStr             ; imprime o nome

    load r0, ferr               ; r0 = tipo da acao = ferr + 1 (demolir = 0)
    inc r0
    loadn r1, #6                ; passou da ultima ferramenta
    cmp r0, r1
    jne DesenhaRoleta_preco     ; senao mantem o tipo
    loadn r0, #0                ; volta para demolir
DesenhaRoleta_preco:
    push r0                     ; guarda o tipo
    call Preco                  ; r0 = preco do tipo
    mov r4, r0                  ; r4 = preco atual
    pop r0                      ; recupera o tipo
DesenhaRoleta_cor:
    loadn r3, #0                ; cor: branco, ou vermelho se nao da
    load r1, dinheiro           ; r1 = dinheiro
    cmp r1, r4                  ; dinheiro contra o preco
    jle DesenhaRoleta_vermelho  ; falta dinheiro
    loadn r1, #5                ; tipo 5 = usina grande
    cmp r0, r1
    jne DesenhaRoleta_imprime   ; outro tipo, libera
    load r1, popul              ; usina grande travada antes de 20 mil
    loadn r2, #2000             ; limite de populacao
    cmp r1, r2
    jeg DesenhaRoleta_imprime   ; populacao suficiente, libera
DesenhaRoleta_vermelho:
    loadn r3, #2304             ; cor vermelha
DesenhaRoleta_imprime:
    mov r0, r4                  ; r0 = preco
    loadn r1, #158              ; posicao do preco
    loadn r2, #5                ; 5 digitos
    call ImprimeNum             ; imprime o preco
    pop r4                      ; restaura registradores
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; DesenhaSetas: setas brancas da roleta (colunas 11 e 24 da linha 3)
DesenhaSetas:
    push r0                     ; salva registradores
    push r1
    load r0, iconeSeta_esq      ; r0 = icone da seta esquerda
    loadn r1, #131              ; coluna 11 da linha 3
    outchar r0, r1              ; desenha a seta
    load r0, iconeSeta_dir      ; r0 = icone da seta direita
    loadn r1, #144              ; coluna 24 da linha 3
    outchar r0, r1              ; desenha a seta
    pop r1                      ; restaura registradores
    pop r0
    rts

; ApagaSeta: r0 = posicao da seta que some; AnimaSeta a traz de volta
ApagaSeta:
    push r0                     ; salva registradores
    push r1
    call DesenhaSetas           ; a outra seta pode estar apagada ainda
    loadn r1, #32               ; caractere espaco
    outchar r1, r0              ; apaga a seta
    load r0, voltasSeta         ; r0 = voltas da animacao
    store setaVoltas, r0        ; inicia o contador de retorno
    pop r1                      ; restaura registradores
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Rotinas de impressao
; ----------------------------------------------------------------------------
; ImprimeStr: r0 = posicao, r1 = texto (termina em '\0'), r2 = cor
ImprimeStr:
    push r0                     ; salva registradores
    push r1
    push r3
    push r4
    loadn r3, #0                ; r3 = terminador da string
ImprimeStr_loop:
    loadi r4, r1                ; le o proximo caractere
    cmp r4, r3
    jeq ImprimeStr_fim          ; terminador, acabou
    add r4, r4, r2              ; soma a cor
    outchar r4, r0              ; desenha na tela
    inc r0                      ; proxima posicao
    inc r1                      ; proximo caractere
    jmp ImprimeStr_loop         ; repete
ImprimeStr_fim:
    pop r4                      ; restaura registradores
    pop r3
    pop r1
    pop r0
    rts

; ImprimeNum: r0 = valor, r1 = posicao do ULTIMO digito, r2 = digitos,
; r3 = cor. Completa com zeros a esquerda.
ImprimeNum:
    push r0                     ; salva registradores
    push r1
    push r2
    push r4
    push r5
    loadn r4, #10               ; base decimal
ImprimeNum_loop:
    mod r5, r0, r4              ; digito atual
    div r0, r0, r4              ; descarta o digito
    push r4                     ; guarda a base
    loadn r4, #'0'              ; codigo do caractere zero
    add r5, r5, r4              ; digito vira caractere
    pop r4                      ; recupera a base
    add r5, r5, r3              ; soma a cor
    outchar r5, r1              ; escreve o digito
    dec r1                      ; vai para o digito da esquerda
    dec r2                      ; um digito a menos
    jnz ImprimeNum_loop         ; repete ate completar os digitos
    pop r5                      ; restaura registradores
    pop r4
    pop r2
    pop r1
    pop r0
    rts

; ImprimeNum0: valor em dezenas: imprime r0 com 5 digitos terminando em r1
; e um '0' depois (r3 = cor)
ImprimeNum0:
    push r1                     ; salva registradores
    push r2
    push r4
    loadn r2, #5                ; 5 digitos
    call ImprimeNum             ; imprime o valor
    inc r1                      ; posicao logo apos o ultimo digito
    loadn r4, #'0'              ; caractere zero
    add r4, r4, r3              ; soma a cor
    outchar r4, r1              ; escreve o zero final
    pop r4                      ; restaura registradores
    pop r2
    pop r1
    rts

; ApagaTela: 1200 espacos
ApagaTela:
    push r0                     ; salva registradores
    push r1
    push r2
    loadn r0, #0                ; posicao inicial
    loadn r1, #1200             ; total de posicoes da tela
    loadn r2, #32               ; codigo do espaco
ApagaTela_loop:
    outchar r2, r0              ; apaga a posicao
    inc r0                      ; proxima posicao
    cmp r0, r1
    jne ApagaTela_loop          ; repete ate cobrir a tela
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

; SomaSat: r0 = min(r0 + r1, 60000), para nao estourar 16 bits
SomaSat:
    push r2                     ; salva r2
    loadn r2, #60000            ; limite
    sub r2, r2, r1              ; folga ate o limite
    cmp r0, r2
    jgr SomaSat_cheio           ; passaria do limite
    add r0, r0, r1              ; soma normal
    pop r2                      ; restaura r2
    rts
SomaSat_cheio:
    loadn r0, #60000            ; satura no limite
    pop r2                      ; restaura r2
    rts

; Rand: r0 = numero sorteado de 0 a 255
;   gerador congruente: semente = (semente * 25173 + 13849) mod 65536;
;   usa os 8 bits de cima, que variam mais que os de baixo
Rand:
    push r1                     ; salva r1
    load r0, semente            ; le a semente
    loadn r1, #25173            ; multiplicador
    mul r0, r0, r1              ; semente * multiplicador
    loadn r1, #13849            ; incremento
    add r0, r0, r1              ; soma o incremento
    loadn r1, #65535            ; mascara de 16 bits
    and r0, r0, r1              ; mod 65536
    store semente, r0           ; guarda a nova semente
    shiftr0 r0, #8              ; fica com os 8 bits de cima
    pop r1                      ; restaura r1
    rts

; GeraTerreno: 6 manchas de terra de ate 3 x 3 blocos em lugares sorteados
; (o resto ja e' grama: NovoJogo zera o terreno)
GeraTerreno:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    push r5
    push r6
    push r7

    loadn r7, #6                ; r7 = manchas que faltam
GeraTerreno_mancha:
    call Rand                   ; centro sorteado: r5 = linha, r6 = coluna
    loadn r2, #13               ; 13 linhas possiveis
    mod r5, r0, r2              ; linha sorteada
    call Rand
    loadn r2, #20               ; 20 colunas possiveis
    mod r6, r0, r2              ; coluna sorteada
    loadn r3, #0                ; r3 = dl (0 a 2: linha - 1 a linha + 1)
GeraTerreno_dl:
    loadn r4, #0                ; r4 = dc
GeraTerreno_dc:
    add r1, r5, r3              ; r1 = linha + dl (1 a 13 = dentro do mapa)
    loadn r2, #0                ; linha 0 e' borda
    cmp r1, r2
    jeq GeraTerreno_pula        ; fora do mapa, pula
    loadn r2, #14               ; linha 14 e' borda
    cmp r1, r2
    jeq GeraTerreno_pula        ; fora do mapa, pula
    add r2, r6, r4              ; r2 = coluna + dc (1 a 20 = dentro)
    push r3                     ; guarda dl
    loadn r3, #0                ; coluna 0 e' borda
    cmp r2, r3
    pop r3                      ; recupera dl
    jeq GeraTerreno_pula        ; fora do mapa, pula
    push r3                     ; guarda dl
    loadn r3, #21               ; coluna 21 e' borda
    cmp r2, r3
    pop r3                      ; recupera dl
    jeq GeraTerreno_pula        ; fora do mapa, pula
    dec r1                      ; r1 = bloco = (linha - 1) * 20 + (coluna - 1)
    dec r2
    push r3                     ; guarda dl
    loadn r3, #20               ; 20 colunas por linha
    mul r1, r1, r3              ; linha * 20
    add r1, r1, r2              ; soma a coluna
    pop r3                      ; recupera dl
    loadn r2, #1                ; o centro sempre vira terra, os vizinhos
    cmp r3, r2                  ; so com chance de 1/2
    jne GeraTerreno_sorteia     ; nao e' linha central, vai sortear
    cmp r4, r2                  ; dc tambem e' 1?
    jeq GeraTerreno_terra       ; e' o centro, vira terra
GeraTerreno_sorteia:
    call Rand                   ; sorteia
    loadn r2, #2
    mod r0, r0, r2              ; resultado 0 ou 1
    loadn r2, #0
    cmp r0, r2
    jne GeraTerreno_pula        ; sem terra aqui, pula
GeraTerreno_terra:
    loadn r2, #terreno          ; base do vetor terreno
    add r2, r2, r1              ; endereco do bloco
    loadn r0, #1                ; codigo da terra
    storei r2, r0               ; marca o bloco como terra
GeraTerreno_pula:
    inc r4                      ; proxima coluna
    loadn r2, #3                ; 3 colunas por linha
    cmp r4, r2
    jne GeraTerreno_dc          ; repete as colunas
    inc r3                      ; proxima linha
    cmp r3, r2
    jne GeraTerreno_dl          ; repete as linhas
    dec r7                      ; uma mancha a menos
    jnz GeraTerreno_mancha      ; proxima mancha

    pop r7                      ; restaura registradores
    pop r6
    pop r5
    pop r4
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; EsperaEnter: espera ENTER (13) piscando um texto
;   r0 = posicao, r1 = texto, r2 = cor. O texto troca a cada voltasPisca
;   voltas (~0,5 s); apagado = impresso em preto. O tempo que o jogador demora
;   muda a semente do sorteio.
EsperaEnter:
    push r3                     ; salva registradores
    push r4
    push r5
    push r6
    call ImprimeStr             ; mostra o texto aceso
    loadn r4, #0                ; voltas desde a ultima troca
    loadn r5, #1                ; 1 = texto aceso
EsperaEnter_loop:
    load r3, semente            ; le a semente
    inc r3                      ; avanca a semente
    store semente, r3           ; guarda a semente
    inchar r3                   ; le o teclado
    loadn r6, #13               ; codigo do enter
    cmp r3, r6
    jeq EsperaEnter_fim         ; enter, sai
    call Espera                 ; pausa curta
    inc r4                      ; conta a volta
    load r6, voltasPisca        ; voltas por troca
    cmp r4, r6
    jne EsperaEnter_loop        ; ainda nao e' hora de trocar
    loadn r4, #0                ; zera a contagem
    loadn r6, #1
    xor r5, r5, r6              ; inverte aceso e apagado
    jz EsperaEnter_apaga        ; ficou apagado
    call ImprimeStr             ; mostra o texto aceso
    jmp EsperaEnter_loop        ; volta ao laco
EsperaEnter_apaga:
    push r2                     ; guarda a cor
    loadn r2, #3840             ; preto
    call ImprimeStr             ; apaga o texto
    pop r2                      ; restaura a cor
    jmp EsperaEnter_loop        ; volta ao laco
EsperaEnter_fim:
    push r0                     ; guarda a posicao
    loadn r0, #somEnter         ; som de confirmacao
    call Som                    ; toca o som
    pop r0                      ; restaura a posicao
    pop r6                      ; restaura registradores
    pop r5
    pop r4
    pop r3
    rts

; ImprimeTabela: r1 = tabela de textos (posicao, cor, texto)..., terminada
; por posicao 65535
ImprimeTabela:                  ; salva registradores
    push r0
    push r1
    push r2
    push r3
    push r4
    mov r3, r1                  ; r3 = ponteiro na tabela
    loadn r4, #65535            ; marca de fim da tabela
ImprimeTabela_loop:
    loadi r0, r3                ; le a posicao
    cmp r0, r4
    jeq ImprimeTabela_fim       ; fim da tabela
    inc r3                      ; avanca para a cor
    loadi r2, r3                ; le a cor
    inc r3                      ; avanca para o texto
    loadi r1, r3                ; le o endereco do texto
    inc r3                      ; proxima entrada
    call ImprimeStr             ; imprime o texto
    jmp ImprimeTabela_loop      ; repete
ImprimeTabela_fim:
    pop r4                      ; restaura registradores
    pop r3
    pop r2
    pop r1
    pop r0
    rts

; DesenhaGlifo: desenha 2 x 2 caracteres. r0 = posicao do canto superior
; esquerdo, r1 = os 4 caracteres (sup. esq., sup. dir., inf. esq., inf. dir.),
; r2 = cor
DesenhaGlifo:
    push r0                     ; salva registradores
    push r1
    push r3
    loadi r3, r1                ; le o caractere superior esquerdo
    add r3, r3, r2              ; soma a cor
    outchar r3, r0              ; desenha o caractere
    inc r0                      ; coluna ao lado
    inc r1                      ; proximo caractere
    loadi r3, r1                ; le o caractere superior direito
    add r3, r3, r2
    outchar r3, r0
    loadn r3, #39               ; desce uma linha e volta uma coluna
    add r0, r0, r3              ; vai para a linha de baixo
    inc r1                      ; proximo caractere
    loadi r3, r1                ; le o caractere inferior esquerdo
    add r3, r3, r2
    outchar r3, r0
    inc r0                      ; coluna ao lado
    inc r1                      ; proximo caractere
    loadi r3, r1                ; le o caractere inferior direito
    add r3, r3, r2
    outchar r3, r0
    pop r3                      ; restaura registradores
    pop r1
    pop r0
    rts

; ----------------------------------------------------------------------------
;  Telas de inicio e de fim
; ----------------------------------------------------------------------------
TelaInicio:
    push r0                     ; salva registradores
    push r1
    push r2
    ; 1a tela: titulo e historia
    call ApagaTela              ; limpa a tela
    loadn r1, #tabTitulo        ; tabela de textos do titulo
    call ImprimeTabela          ; imprime os textos
    loadn r1, #glfTitulo        ; tabela de glifos do titulo
    call DesenhaTabGlifos       ; desenha os glifos
    loadn r0, #1047             ; posicao do texto piscante
    loadn r1, #titEnter         ; texto piscante
    loadn r2, #3328             ; cor do texto
    call EsperaEnter            ; espera o enter
    ; 2a tela: tutorial (legenda e controles)
    call ApagaTela              ; limpa a tela
    loadn r1, #tabTutorial      ; tabela de textos do tutorial
    call ImprimeTabela          ; imprime os textos
    loadn r1, #glfTutorial      ; tabela de glifos do tutorial
    call DesenhaTabGlifos       ; desenha os glifos
    loadn r0, #1088             ; posicao do texto piscante
    loadn r1, #tutEnter         ; texto piscante
    loadn r2, #3328             ; cor do texto
    call EsperaEnter            ; espera o enter
    pop r2                      ; restaura registradores
    pop r1
    pop r0
    rts

; DesenhaTabGlifos: r1 = tabela (posicao, deslocamento no vetor glifo, cor)...,
; terminada por posicao 65535
DesenhaTabGlifos:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    push r4
    mov r3, r1                  ; r3 = ponteiro na tabela
    loadn r4, #65535            ; marca de fim da tabela
DesenhaTabGlifos_loop:
    loadi r0, r3                ; le a posicao
    cmp r0, r4
    jeq DesenhaTabGlifos_fim    ; fim da tabela
    inc r3                      ; avanca para o deslocamento
    loadi r1, r3                ; le o deslocamento no vetor
    loadn r2, #glifo            ; base do vetor glifo
    add r1, r1, r2              ; endereco dos 4 caracteres
    inc r3                      ; avanca para a cor
    loadi r2, r3                ; le a cor
    inc r3                      ; proxima entrada
    call DesenhaGlifo           ; desenha o glifo
    jmp DesenhaTabGlifos_loop   ; repete
DesenhaTabGlifos_fim:
    pop r4                      ; restaura registradores
    pop r3
    pop r2
    pop r1
    pop r0
    rts

TelaFim:
    push r0                     ; salva registradores
    push r1
    push r2
    push r3
    call ApagaTela              ; limpa a tela
    load r0, resultado          ; le o resultado do jogo
    loadn r1, #1                ; 1 = venceu
    cmp r0, r1
    jne TelaFim_prazo           ; senao, fim de prazo

    loadn r2, #2816             ; venceu: "100 MIL HABITANTES / EM ddd DIAS"
    loadn r0, #411              ; posicao da 1a linha
    loadn r1, #fim1             ; texto da vitoria
    call ImprimeStr             ; imprime a 1a linha
    loadn r2, #0                ; cor branca
    loadn r0, #574              ; posicao da 2a linha
    loadn r1, #fim2             ; texto da 2a linha
    call ImprimeStr             ; imprime a 2a linha
    load r0, dia                ; le os dias usados
    loadn r1, #579              ; posicao do ultimo digito
    loadn r2, #3                ; 3 digitos
    loadn r3, #0                ; cor branca
    call ImprimeNum             ; imprime os dias
    jmp TelaFim_enter           ; vai para o enter

TelaFim_prazo:
    loadn r2, #2304             ; prazo: "SEU MANDATO ACABOU / DIA 999 COM ... HABITANTES"
    loadn r0, #411              ; posicao da 1a linha
    loadn r1, #fimP1            ; texto do fim de prazo
    call ImprimeStr             ; imprime a 1a linha
    loadn r2, #0                ; cor branca
    loadn r0, #565              ; posicao da 2a linha
    loadn r1, #fimP2            ; texto da 2a linha
    call ImprimeStr             ; imprime a 2a linha
    load r0, popul              ; le a populacao final
    loadn r1, #581              ; posicao do ultimo digito
    loadn r3, #0                ; cor branca
    call ImprimeNum0            ; imprime a populacao

TelaFim_enter:
    loadn r2, #3328             ; cor do texto
    loadn r0, #845              ; posicao do texto
    loadn r1, #fim3             ; texto do enter
    call EsperaEnter            ; espera o enter
    pop r3                      ; restaura registradores
    pop r2
    pop r1
    pop r0
    rts
