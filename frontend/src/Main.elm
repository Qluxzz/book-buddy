module Main exposing (init, main, update, view)

import Browser
import Dict
import Html
import Html.Attributes
import Html.Events
import Http
import Json.Decode
import Json.Encode
import Process
import Task
import Url.Builder


type alias Flags =
    ()


init : Flags -> ( Model, Cmd Msg )
init _ =
    ( Model "" [] [] Nothing SelectTitlesView, Cmd.none )


main : Program Flags Model Msg
main =
    Browser.document
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        }


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.none


type View
    = SelectTitlesView
    | ResultsView


type alias Model =
    { search : String
    , searchResults : List Book
    , selectedTitles : List Book
    , result : Maybe R
    , currentView : View
    }


type alias R =
    { userBooks : Dict.Dict String (List Book)
    , mostCommonBooks : List Book
    }


rDecoder : Json.Decode.Decoder R
rDecoder =
    Json.Decode.map2 R
        (Json.Decode.field "userBooks" (Json.Decode.dict (Json.Decode.list bookDecoder)))
        (Json.Decode.field "mostCommonBooks" (Json.Decode.list bookDecoder))


type alias Book =
    { id : Int, title : String, author : String }


searchResultsDecoder : Json.Decode.Decoder (List Book)
searchResultsDecoder =
    Json.Decode.list bookDecoder


bookDecoder : Json.Decode.Decoder Book
bookDecoder =
    Json.Decode.map3 Book
        (Json.Decode.field "id" Json.Decode.int)
        (Json.Decode.field "title" Json.Decode.string)
        (Json.Decode.field "author" Json.Decode.string)


type Msg
    = Search String
    | DoSearch String
    | SearchResults (Result Http.Error (List Book))
    | Toggle Book
    | FetchResults
    | Results (Result Http.Error R)
    | ShowTitleSelectionView
    | ShowResultView


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Search query ->
            ( { model | search = query }, Process.sleep 500 |> Task.perform (\_ -> DoSearch query) )

        DoSearch query ->
            if model.search /= query then
                ( model, Cmd.none )

            else
                ( model
                , Http.get
                    { url = Url.Builder.relative [ "api", "search" ] [ Url.Builder.string "query" query ]
                    , expect = Http.expectJson SearchResults searchResultsDecoder
                    }
                )

        SearchResults result ->
            case result of
                Ok r ->
                    ( { model | searchResults = r }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        Toggle value ->
            if List.member value model.selectedTitles then
                ( { model | selectedTitles = List.filter ((/=) value) model.selectedTitles }, Cmd.none )

            else
                ( { model | selectedTitles = value :: model.selectedTitles }, Cmd.none )

        FetchResults ->
            ( model
            , Http.post
                { url = Url.Builder.relative [ "api", "results" ] []
                , body =
                    Http.jsonBody <|
                        Json.Encode.list Json.Encode.int (List.map .id model.selectedTitles)
                , expect = Http.expectJson Results rDecoder
                }
            )

        Results v ->
            case v of
                Ok v2 ->
                    ( { model | result = Just v2, currentView = ResultsView }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        ShowTitleSelectionView ->
            ( { model | currentView = SelectTitlesView }, Cmd.none )

        ShowResultView ->
            ( { model | currentView = ResultsView }, Cmd.none )



-- VIEW


view : Model -> Browser.Document Msg
view model =
    { title = "Goodreads Buddy"
    , body =
        case model.currentView of
            SelectTitlesView ->
                [ selectTitlesView model ]

            ResultsView ->
                [ Maybe.map (resultView (List.length model.selectedTitles)) model.result |> Maybe.withDefault (Html.text "") ]
    }


resultView : Int -> R -> Html.Html Msg
resultView selectedBooks { mostCommonBooks, userBooks } =
    Html.div []
        [ Html.p [] [ Html.text <| "Based on the " ++ String.fromInt selectedBooks ++ " books you've selected, these books where the most common among the users that have read the same as you!" ]
        , Html.div [ Html.Attributes.style "display" "flex", Html.Attributes.style "gap" "10px" ]
            (List.map bookLink mostCommonBooks)
        , Html.ul []
            (List.map
                (\( userId, books ) ->
                    Html.li []
                        [ Html.text <| userId ++ " had the most books in common with you. Here are some of their other favorites"
                        , Html.ul [] (List.map bookLink books |> List.map (\link -> Html.li [] [ link ]))
                        ]
                )
                (userBooks |> Dict.toList)
            )
        , Html.button [ Html.Events.onClick ShowTitleSelectionView ] [ Html.text "Go back and change selection" ]
        ]


selectTitlesView : Model -> Html.Html Msg
selectTitlesView model =
    Html.div [ Html.Attributes.style "display" "flex" ]
        [ Html.div []
            [ Html.label []
                [ Html.text "Search for the titles you want to find matches for:"
                , Html.input [ Html.Attributes.type_ "text", Html.Events.onInput Search, Html.Attributes.value model.search, Html.Attributes.placeholder "Search for a book title" ] []
                ]
            , Html.button [ Html.Events.onClick FetchResults, Html.Attributes.disabled (List.isEmpty model.selectedTitles) ] [ Html.text "Find matches" ]
            , case model.result of
                Just _ ->
                    Html.button [ Html.Events.onClick ShowResultView ] [ Html.text "Show current result" ]

                Nothing ->
                    Html.text ""
            ]
        , Html.div [ Html.Attributes.style "max-height" "200px", Html.Attributes.style "overflow" "auto" ]
            [ Html.table []
                [ Html.thead []
                    [ Html.tr []
                        [ Html.td [] [ Html.text "Title" ]
                        ]
                    ]
                , Html.tbody []
                    (List.map
                        (\searchResult ->
                            Html.tr [ Html.Attributes.classList [ ( "selected", List.member searchResult model.selectedTitles ) ] ]
                                [ Html.td [ Html.Events.onClick (Toggle searchResult) ]
                                    [ Html.text searchResult.title
                                    , Html.br [] []
                                    , Html.i [] [ Html.text searchResult.author ]
                                    ]
                                ]
                        )
                        model.searchResults
                    )
                ]
            ]
        , Html.aside [ Html.Attributes.style "flex-basis" "40%", Html.Attributes.style "flex-shrink" "0", Html.Attributes.style "flex-grow" "0" ]
            [ Html.p [] [ Html.text "Selected titles" ]
            , Html.table []
                [ Html.thead []
                    [ Html.tr []
                        [ Html.td [] [ Html.text "" ]
                        , Html.td [] [ Html.text "Title" ]
                        ]
                    ]
                , Html.tbody []
                    (List.map
                        (\searchResult ->
                            Html.tr []
                                [ Html.td [ Html.Events.onClick (Toggle searchResult) ]
                                    [ Html.text searchResult.title
                                    , Html.br [] []
                                    , Html.i [] [ Html.text searchResult.author ]
                                    ]
                                ]
                        )
                        model.selectedTitles
                    )
                ]
            ]
        ]


bookLink : Book -> Html.Html msg
bookLink { id, title, author } =
    Html.a [ Html.Attributes.href ("https://www.goodreads.com/book/show/" ++ String.fromInt id), Html.Attributes.target "_blank" ]
        [ Html.text title
        , Html.br [] []
        , Html.i [] [ Html.text author ]
        ]
