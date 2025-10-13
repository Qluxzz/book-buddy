port module Main exposing (init, main, update, view)

import Book exposing (Book)
import Browser
import Html
import Html.Attributes
import Html.Events
import Json.Decode
import Json.Encode
import Process
import SimilarBooks
import Task


type alias Flags =
    ()


init : Flags -> ( Model, Cmd Msg )
init _ =
    ( { search = ""
      , query = ""
      , searchResults = []
      , selectedTitles = []
      , result = Nothing
      , currentView = SelectTitlesView
      , loading = True
      }
    , Cmd.none
    )


main : Program Flags Model Msg
main =
    Browser.element
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ searchResult OnSearchResult
        , returnResult OnResult
        ]


type View
    = SelectTitlesView
    | ResultsView


type alias Model =
    { search : String
    , query : String
    , searchResults : List Book
    , selectedTitles : List Book
    , result : Maybe SimilarBooks.Res
    , currentView : View
    , loading : Bool
    }


type Msg
    = Search String
    | DoSearch String
    | Toggle Book
    | FetchResults
    | OnResult Json.Encode.Value
    | OnSearchResult Json.Encode.Value
    | ShowTitleSelectionView
    | ShowResultView


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Search query ->
            ( { model | search = query }
            , if String.length query > 3 then
                Process.sleep 500 |> Task.perform (\_ -> DoSearch query)

              else
                Cmd.none
            )

        DoSearch query ->
            if model.search /= query then
                ( model, Cmd.none )

            else
                ( { model | query = query }, search query )

        OnSearchResult v ->
            case Json.Decode.decodeValue (Json.Decode.list Book.decodeBook) v of
                Ok v2 ->
                    ( { model | searchResults = v2 }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        OnResult v ->
            case Json.Decode.decodeValue SimilarBooks.decodeRes v of
                Ok v2 ->
                    ( { model | result = Just v2, currentView = ResultsView }, Cmd.none )

                Err err ->
                    Debug.log "error" err
                        |> (\_ ->
                                ( model, Cmd.none )
                           )

        Toggle value ->
            if List.member value model.selectedTitles then
                ( { model | selectedTitles = List.filter ((/=) value) model.selectedTitles }, Cmd.none )

            else
                ( { model | selectedTitles = value :: model.selectedTitles }, Cmd.none )

        FetchResults ->
            let
                selectedIds =
                    model.selectedTitles |> List.map .id
            in
            ( model
            , getResults selectedIds
            )

        ShowTitleSelectionView ->
            ( { model | currentView = SelectTitlesView }, Cmd.none )

        ShowResultView ->
            ( { model | currentView = ResultsView }, Cmd.none )


port search : String -> Cmd msg


port searchResult : (Json.Encode.Value -> msg) -> Sub msg


port getResults : List Int -> Cmd msg


port returnResult : (Json.Encode.Value -> msg) -> Sub msg



-- VIEW


view : Model -> Html.Html Msg
view model =
    Html.div []
        [ selectTitlesView model
        , Maybe.map (resultView (model.currentView == ResultsView) (List.length model.selectedTitles)) model.result |> Maybe.withDefault (Html.text "")
        ]


resultView : Bool -> Int -> SimilarBooks.Res -> Html.Html Msg
resultView visible selectedBooks { mostCommonBooks, similarUsers } =
    Html.div [ Html.Attributes.style "overflow" "hidden", Html.Attributes.classList [ ( "hidden", not visible ) ] ]
        [ Html.p [] [ Html.text <| "Based on the " ++ String.fromInt selectedBooks ++ " books you've selected, these books have been read the most by users most similar to you!" ]
        , Html.div [ Html.Attributes.style "display" "flex", Html.Attributes.style "gap" "10px" ]
            (List.map bookLink mostCommonBooks)
        , Html.div [ Html.Attributes.style "border-top" "2px solid #ccc", Html.Attributes.style "padding-top" "10px", Html.Attributes.style "overflow" "auto", Html.Attributes.style "margin-top" "10px" ]
            [ Html.ul []
                (List.map
                    (\{ userId, inCommon, books } ->
                        Html.li []
                            [ Html.text <| String.fromInt userId ++ " had " ++ String.fromInt inCommon ++ " books in common with you. Here are some of their other favorites"
                            , Html.ul [] (List.map bookLink books |> List.map (\link -> Html.li [] [ link ]))
                            ]
                    )
                    similarUsers
                )
            ]
        , Html.button
            [ Html.Attributes.style "position" "fixed", Html.Attributes.style "top" "10px", Html.Attributes.style "left" "10px", Html.Events.onClick ShowTitleSelectionView ]
            [ Html.text "Go back and change selection" ]
        ]


selectTitlesView : Model -> Html.Html Msg
selectTitlesView model =
    Html.div [ Html.Attributes.style "display" "flex", Html.Attributes.style "gap" "10px", Html.Attributes.classList [ ( "hidden", model.currentView /= SelectTitlesView ) ] ]
        [ Html.div []
            [ Html.label []
                [ Html.text "Search for the titles you want to find matches for:"
                , Html.br [] []
                , Html.input [ Html.Attributes.style "margin-left" "10px", Html.Attributes.type_ "text", Html.Events.onInput Search, Html.Attributes.value model.search, Html.Attributes.placeholder "Search for a book title" ] []
                ]
            , Html.button [ Html.Attributes.style "margin-left" "10px", Html.Events.onClick FetchResults, Html.Attributes.disabled (List.isEmpty model.selectedTitles) ] [ Html.text "Find matches" ]
            , case model.result of
                Just _ ->
                    Html.button [ Html.Attributes.style "margin-left" "10px", Html.Events.onClick ShowResultView ] [ Html.text "Show current result" ]

                Nothing ->
                    Html.text ""
            ]
        , titleSelector model.searchResults
        , Html.div [ Html.Attributes.class "selected-titles" ]
            [ Html.p [] [ Html.text <| "Selected titles (" ++ String.fromInt (List.length model.selectedTitles) ++ ")" ]
            , titleSelector model.selectedTitles
            ]
        ]


titleSelector : List Book -> Html.Html Msg
titleSelector books =
    Html.div [ Html.Attributes.class "title-selector" ]
        [ Html.table [ Html.Attributes.style "width" "100%" ]
            [ Html.tbody []
                (List.map
                    (\book ->
                        Html.tr []
                            [ Html.td [ Html.Events.onClick (Toggle book) ]
                                [ Html.text book.title
                                , Html.br [] []
                                , Html.i [] [ Html.text book.author ]
                                ]
                            ]
                    )
                    books
                )
            ]
        ]


bookLink : { r | id : Int, title : String, author : String } -> Html.Html msg
bookLink { id, title, author } =
    Html.span []
        [ Html.a
            [ Html.Attributes.href ("https://www.goodreads.com/book/show/" ++ String.fromInt id), Html.Attributes.target "_blank" ]
            [ Html.text title
            ]
        , Html.br [] []
        , Html.i [] [ Html.text author ]
        ]
